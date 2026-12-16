# Custom Universal Developer Image for Dev Spaces

This demo builds a custom workspace image for OpenShift Dev Spaces and makes it
the cluster default. The stock Universal Developer Image follows RHEL 9's
language versions; this one moves to newer Python, Node.js and .NET runtimes,
keeps the rest of the toolchain, and bakes in pinned, digest-verified AI coding
assistants that each project can switch on in its devfile, with nothing
downloaded when a workspace starts (so it also works disconnected). It is here
to show how a platform team can update and govern developer tooling centrally,
and it documents the Dev Spaces pitfalls that break custom images. It builds on
`openshift-devspaces`.

Tested: 2026-11-04, ROSA HCP 4.22.12, Dev Spaces 3.31.2 (UDI 3.31.2 base; image
built from GitHub main by the BuildConfig, workspace opened by a person in the
browser). 2026-12-14, OSD on GCP 4.22.13, Dev Spaces 3.31.5 (image built from
GitHub main by the BuildConfig in 6 to 10 minutes, workspace opened by a person
in the browser, alongside the `demo-source2image` one). 2026-12-16, ROSA HCP
4.22.12, Dev Spaces 3.32.0 (UDI 3.32 base; image built by the BuildConfig in 4
minutes, workspace from the devfile opened by a person in the browser: Python
3.14.10, Node v24.22.0, .NET 10.0.116, all three extensions in the image).

The UDI tracks RHEL 9, so its runtimes lag:

| Tool | Shipped UDI | This image |
|:---|:---|:---|
| Python | 3.9.25 | **3.14.x** (3.14.8 at the first test; the newest 3.14 package at build time) |
| Node | 22.23.2 | **24.22.0** |
| .NET SDK | 8.0.131 | **10.0.114** (the newest 10.0 package at build time) |

Java 17, Go, Maven, Git, podman and the rest are inherited unchanged.

It also carries the approved AI coding assistants, pinned and digest-verified:

| Tool | Version | Where |
|:---|:---|:---|
| Kilo Code | 7.8.14 | `/opt/extensions/kilocode.vsix` |
| OpenCode (editor shim) | 1.0.0 | `/opt/extensions/opencode.vsix` |
| Continue | 2.1.0 | `/opt/extensions/continue.vsix` |
| OpenCode CLI | 1.19.3 | `/usr/bin/opencode` |

**One image serves every combination.** The `.vsix` files are inert until a
path is listed in `DEFAULT_EXTENSIONS`, which che-code reads at editor startup,
so no agent / Kilo / OpenCode / both is a devfile string rather than four
images. Baking them in also means nothing is downloaded when a workspace
starts: ~190 MB per start otherwise, and a hard failure on a disconnected
cluster.

## Prerequisites

- [`openshift-devspaces/`](../openshift-devspaces/) deployed (operator + CheCluster)
- `oc` CLI logged in as cluster-admin

## Why a custom image at all

There is no newer base to switch to. The community image
(`quay.io/devfile/universal-developer-image:ubi9-latest`) carries the same
Python 3.9.25 / Node 22 / .NET 8, and neither image ships `nvm`, `pyenv` or
`sdkman`. Installing at workspace start is not an option either: the
container runs as an arbitrary non-root UID, so `microdnf install` fails, and
user-local installs would add several hundred MB to every workspace start.

Python 3.14 and .NET 10 are already packaged for RHEL 9.8. Node 24 is not
(the module stream stops at 22), so it comes from nodejs.org.

## Setup

### 1. Build the image

The build pulls `FROM registry.redhat.io`, and **builds do not inherit the
cluster's global pull secret**. Copy it into the build namespace first:

```bash
oc apply -f buildconfig.yaml

# Piped straight through: the pull secret is never written to disk
oc get secret/pull-secret -n openshift-config \
  -o jsonpath='{.data.\.dockerconfigjson}' | base64 -d \
  | oc create secret generic redhat-registry -n custom-udi \
      --from-file=.dockerconfigjson=/dev/stdin \
      --type=kubernetes.io/dockerconfigjson
oc secrets link builder redhat-registry -n custom-udi --for=pull

oc start-build custom-udi -n custom-udi --follow
```

### 2. Let workspaces pull it

Workspaces run in per-user namespaces and cannot pull from another
namespace's image stream by default:

```bash
oc policy add-role-to-group system:image-puller system:authenticated -n custom-udi
```

It prints `Warning: Group 'system:authenticated' not found`. That is harmless:
`system:authenticated` is a virtual group with no Group object, and the role
binding is still created.

### 3. Make it the default

```bash
oc patch checluster devspaces -n openshift-operators --type=merge \
  --patch-file checluster-patch.yaml
```

This covers workspaces created without their own devfile. **A devfile that
names its own container image still wins**. That is by design, so update any
devfile you want on the new image.

### 4. Verify

Either start a workspace from this demo's devfile, which installs the three
baked-in extensions (nothing is downloaded at start) and prints the versions:

```
https://<devspaces-url>#https://github.com/andyrepton/managed-openshift-demos?devfilePath=demo-custom-udi/devfile.yaml
```

Or create a workspace with no devfile at all, which is what exercises the
`defaultComponents` setting from step 3. Then in its terminal:

```bash
python3 --version   # 3.14.8 (or a newer 3.14 patch)
node --version      # v24.22.0
dotnet --version    # 10.0.114 (or a newer 10.0 patch)
```

In a workspace from the devfile, check that every extension it installs is in
the image (three `ok` lines):

```bash
for f in $(echo "$DEFAULT_EXTENSIONS" | tr ';' ' '); do test -f "$f" && echo "ok $f" || echo "MISSING $f"; done
```

Workspaces must be **new**. Reopening a stopped workspace keeps the old
image and the old `/projects` volume.

## Tracking what is in the image

[`extensions.json`](extensions.json) is the single source of truth. The
Containerfile reads it at build time and **fails the build on a digest
mismatch**; nothing is pulled from `latest`, because an image whose contents
depend on the day it was built cannot be reasoned about.

```bash
python3 -I scripts/check-extensions.py           # report drift
python3 -I scripts/check-extensions.py --check   # exit 1 if a pin is stale
```

Upstream keeps releasing, so the report lists newer versions over time. That
is expected and does not affect a build: the pinned versions still download
and verify.

It never edits the manifest. Bumping a version means changing the version
**and** the sha256 together, and a script that rewrote both from whatever
upstream served today would defeat the point of pinning them.

Publish what the built image contains, so a self-service form can offer
exactly that rather than a hardcoded list that drifts:

```bash
python3 -I scripts/publish-capabilities.py --apply
```

That writes a `udi-capabilities` ConfigMap read by
[demo-rhdh-devspaces-self-service](../demo-rhdh-devspaces-self-service).

## Writing a custom UDI: what actually matters

Most of this is not obvious, and getting it wrong fails quietly.

### Extensions go in `/opt`, like everything else

`/opt/extensions`, outside the persisted home, group-0 readable for the
arbitrary UID. A `.vsix` under `/home/user` would vanish on first start when
the PVC mounts over it (the same trap as any other tool).

### Never install into `/home/user`

With `persistUserHome` enabled (check with
`oc get checluster devspaces -n openshift-operators -o jsonpath='{.spec.devEnvironments.persistUserHome}'`),
a PVC is mounted over `/home/user`, **replacing whatever the image put
there**. A binary installed to `/home/user/bin` at build time simply
disappears on first start.

Install to `/opt` or `/usr` instead. Both are outside the persisted volume.

If you do need content in the home directory, stage it in `/home/tooling` and
link it:

```dockerfile
RUN stow -t /home/user/ -d /home/tooling/ --no-folding
```

This needs `stow >= 2.4.0` and `HOME=/home/user`. For files users edit in
place (`.bashrc`, `.viminfo`), list them in `/home/tooling/.copy-files` so
they are copied rather than symlinked.

### `stow` runs once per PVC, not per image

An `init-persistent-home` init container stows the first time a volume is
mounted. **Rebuilding the image does not re-stow an existing workspace.**
After changing the image, delete the workspace *and its PVC*. Reopening a
stopped workspace keeps the old contents. Check `/home/user/.stow.log` when
debugging a tool that "vanished".

### `/usr/local/bin` is not on the PATH

The UDI sets its PATH explicitly, and `/usr/local/bin` is absent:

```
/home/user/.local/bin:/home/user/bin:/usr/share/Modules/bin:...:/usr/bin:...
```

Symlinks there are silently ignored. Editing a shell profile does not work
either, because those files live in the persisted home. Replacing the entries
in `/usr/bin` is the only reliable option.

### Repointing `python3` is safe, but check first

The package manager in the Dev Spaces UDI (3.31 and 3.32) is `microdnf`, a compiled
binary rather than a Python script, so repointing `/usr/bin/python3` to 3.14
cannot affect it (checked: `/usr/bin/microdnf` is an ELF executable). A few unrelated RHEL
tools (`cockpit-bridge`, `udica`, flatpak helpers) do follow the symlink and
are untested on 3.14; none is used in a workspace.

Note that `pip3` resolves to a pre-existing `/home/user/.local/bin/pip3` tied
to the old interpreter, and that path comes from the PVC so the image cannot
fix it. Use `python3 -m pip` or `pip3.14`.

### Arbitrary UID

OpenShift assigns a random UID with supplemental group 0, and the workspace
user cannot `chgrp` anything themselves. Permissions must be baked in:

```dockerfile
RUN chgrp -R 0 /home /opt/node && chmod -R g=u /home /opt/node
```

### Keep `openssl` and `libbrotli`

Code - OSS will not start without them. They come from the base image; do not
remove them while slimming an image down.

### Use `.tar.gz`, not `.tar.xz`

The base image has no `xz` binary, so an `xz` tarball fails to extract mid
build. Either use the gzip tarball or install `xz` first.

## Cleanup

```bash
oc patch checluster devspaces -n openshift-operators --type=json \
  -p '[{"op":"remove","path":"/spec/devEnvironments/defaultComponents"}]'
oc delete -f buildconfig.yaml
```

Existing workspaces keep running on the old image until they are deleted and
recreated.
