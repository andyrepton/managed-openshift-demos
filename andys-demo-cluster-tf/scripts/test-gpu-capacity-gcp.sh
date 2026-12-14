#!/usr/bin/env bash
#
# Test GPU machine type capacity across the zones of a Google Cloud region.
# Creates a temporary VPC and subnet, launches a real instance per zone to
# confirm capacity (a quota check does not show a zone stockout), deletes it,
# then deletes the network.
#
# Usage: ./test-gpu-capacity-gcp.sh <project> <region> [machine-type ...]
#
# If no machine types are given, discovers every machine type with built-in
# GPUs in the region (A2, A3, A4, G2, G4 and similar). N1 VMs with attached
# GPUs are not covered.
#
# Examples:
#   ./test-gpu-capacity-gcp.sh my-project europe-west4 g2-standard-4
#   ./test-gpu-capacity-gcp.sh my-project us-central1 g4-standard-48 a3-highgpu-1g
#
set -euo pipefail

PROJECT="${1:?Usage: $0 <project> <region> [machine-type ...]}"
REGION="${2:?Usage: $0 <project> <region> [machine-type ...]}"
shift 2

G=(gcloud --project "$PROJECT" --quiet)

if [ $# -gt 0 ]; then
  MACHINE_TYPES=("$@")
else
  echo "Discovering GPU machine types in $REGION..."
  MACHINE_TYPES=()
  while IFS= read -r line; do
    MACHINE_TYPES+=("$line")
  done < <(
    "${G[@]}" compute machine-types list \
      --filter="zone ~ ^${REGION}- AND accelerators:*" \
      --format='value(name)' | sort -u
  )
  echo "Found ${#MACHINE_TYPES[@]} types"
fi

SUFFIX=$(LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 6 || true)
NETWORK="gpu-capacity-test-$SUFFIX"
SUBNET="$NETWORK"

echo ""
echo "Project: $PROJECT"
echo "Region:  $REGION"
echo "Types:   ${MACHINE_TYPES[*]}"

echo ""
echo "Creating temporary network $NETWORK..."
OUT=$("${G[@]}" compute networks create "$NETWORK" --subnet-mode=custom 2>&1) ||
  { echo "$OUT"; exit 1; }

cleanup() {
  echo ""
  echo "Cleaning up network $NETWORK..."
  "${G[@]}" compute instances list --filter="labels.purpose=capacity-test AND labels.run=$SUFFIX" \
    --format='value(name,zone.basename())' 2>/dev/null |
    while read -r NAME ZONE; do
      echo "  Deleting instance $NAME ($ZONE)"
      "${G[@]}" compute instances delete "$NAME" --zone="$ZONE" >/dev/null 2>&1 || true
    done
  "${G[@]}" compute networks subnets delete "$SUBNET" --region="$REGION" >/dev/null 2>&1 || true
  "${G[@]}" compute networks delete "$NETWORK" >/dev/null 2>&1 || true
  echo "Done."
}
trap cleanup EXIT

OUT=$("${G[@]}" compute networks subnets create "$SUBNET" --network="$NETWORK" \
  --region="$REGION" --range=10.255.0.0/24 2>&1) || { echo "$OUT"; exit 1; }

# Launch one instance; prints gcloud's output. $4 is the boot disk type.
launch() {
  "${G[@]}" compute instances create "$1" --zone="$2" --machine-type="$3" \
    --subnet="$SUBNET" --no-address \
    --maintenance-policy=TERMINATE \
    --image-family=debian-12 --image-project=debian-cloud \
    --boot-disk-type="$4" --boot-disk-size=20GB \
    --labels="purpose=capacity-test,run=$SUFFIX" 2>&1
}

N=0
for MTYPE in "${MACHINE_TYPES[@]}"; do
  echo "--- $MTYPE ---"

  ZONES=$("${G[@]}" compute machine-types list \
    --filter="name=$MTYPE AND zone ~ ^${REGION}-" \
    --format='value(zone)' 2>/dev/null | sort)

  if [ -z "$ZONES" ]; then
    echo "  Not offered in $REGION"
    echo ""
    continue
  fi

  FOUND=false
  for ZONE in $ZONES; do
    N=$((N + 1))
    NAME="gpu-capacity-test-$SUFFIX-$N"
    echo -n "  $ZONE: "

    RESULT=$(launch "$NAME" "$ZONE" "$MTYPE" pd-balanced) || true
    # Some families (G4, C4, A4 and others) only boot from Hyperdisk.
    if echo "$RESULT" | grep -qiE 'disk type cannot be used by|disk type.*not supported'; then
      RESULT=$(launch "$NAME" "$ZONE" "$MTYPE" hyperdisk-balanced) || true
    fi

    if echo "$RESULT" | grep -qE 'ZONE_RESOURCE_POOL_EXHAUSTED|STOCKOUT|does not have enough resources'; then
      echo "NO CAPACITY"
    elif echo "$RESULT" | grep -qiE 'QUOTA_EXCEEDED|Quota .* exceeded'; then
      echo "QUOTA LIMIT (capacity unknown; quota is per region, so other zones are skipped)"
      echo "    $(echo "$RESULT" | grep -iE 'quota' | head -1 | sed 's/^ *- *//')"
      break
    elif echo "$RESULT" | grep -qE "RUNNING|Created \["; then
      echo "AVAILABLE (deleting $NAME)"
      "${G[@]}" compute instances delete "$NAME" --zone="$ZONE" >/dev/null 2>&1 || true
      FOUND=true
      break
    else
      echo "ERROR: $(echo "$RESULT" | grep -vE '^\s*$' | tail -1 | sed 's/^ *- *//')"
    fi
  done

  if [ "$FOUND" = true ]; then
    echo "  >>> $MTYPE has capacity in $REGION ($ZONE)"
  fi
  echo ""
done
