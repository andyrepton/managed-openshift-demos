# Stage Script: Deploying Segregated GitOps Instances for Developer Teams

This is the presenter's run sheet for the live demo: what to check before you
go on, what to have on screen, what to run and what to say. Setup, the reasons
behind each step and clean up are in the [README](README.md). Everything here
assumes [../openshift-gitops](../openshift-gitops) is installed and the cluster
Argo CD is Available.

Live part: about 4.5 minutes (timed on 2026-12-11 on ROSA HCP 4.22.12,
OpenShift GitOps 1.22.6). Most of it is waiting on Argo CD: the first
Application took 84 s from `oc apply` to **Synced** and **Healthy**, and the
team's Argo CD took 78 s from `oc apply` to `Available` (44 s before the
`ArgoCD` resource exists, then 33 s for it to start). The script gives you
something to say during both waits.

The live part creates two Argo CD Applications in the cluster Argo CD. The
first gives a team a project and admin access; the second does the same and
also gives the team its own Argo CD instance inside that project.

## The day before

1. Install [../openshift-gitops](../openshift-gitops), including its Verify
   step, on the test cluster (the all-in-one ROSA HCP build from
   `andys-demo-cluster-tf/test_all_rosa.tfvars`).
2. Rehearse the whole script below once, end to end. This also pulls the Argo
   CD images onto the workers, so the team instance starts faster on stage.
3. Run the README's [Clean Up](README.md#clean-up) afterwards, so both
   Applications and both projects are gone before the talk.
4. Log in to the cluster Argo CD with "Log in with OpenShift" as the
   `cluster-admin` user. On the test cluster that user is in the
   `cluster-admins` group, which the cluster Argo CD's RBAC maps to
   `role:admin` (`oc get argocd openshift-gitops -n openshift-gitops -o jsonpath='{.spec.rbac.policy}'`).

## 15 minutes before you go on

Point `KUBECONFIG` at the test cluster, then run these from
`demo-deploying-segregated-gitops/` and check each result:

```bash
# You are logged in as a cluster-admin.
oc whoami

# The cluster Argo CD is up: prints Available.
oc get argocd openshift-gitops -n openshift-gitops -o jsonpath='{.status.phase}{"\n"}'

# The cluster Argo CD may create projects and Argo CD instances: prints the binding.
oc get clusterrolebinding gitops-cluster-admin-binding

# Nothing is left over from the rehearsal: expect
# 'Error from server (NotFound): namespaces "..." not found' for both projects,
# and "No resources found in openshift-gitops namespace." (or at least neither
# Application) from the second command.
oc get project namespace-application application1-project
oc get applications -n openshift-gitops

# The URL for the browser tab.
oc get route openshift-gitops-server -n openshift-gitops -o jsonpath='https://{.spec.host}{"\n"}'
```

If either project still exists, run the README's
[Clean Up](README.md#clean-up) now and wait until both report `NotFound`.

Also check:

* You are logged in to the cluster Argo CD in the browser, and the session will
  not expire during the talk.
* The cluster can reach GitHub: both Applications read
  `https://github.com/andyrepton/managed-openshift-demos` at `main`.

## On screen

Open these in order, so you can switch between them with the keyboard:

| Tab | What | Shows before the demo |
|:---|:---|:---|
| 1 | Cluster Argo CD UI (the URL above), **Applications** | No Applications from this demo |
| 2 | `namespace-application/` and `application1-project/argocd.yaml` on GitHub (`main`) or in your editor | The files Argo CD will apply |
| 3 | Terminal in `demo-deploying-segregated-gitops`, `KUBECONFIG` set | |

Zoom the terminal and browser so the back row can read them.

## Running it

### 1. Set the scene (tab 1)

> "When you install OpenShift GitOps you get one Argo CD for the cluster. You
> could run every team through it, but then one bad commit in one repository
> can hurt every team. Instead, the platform team uses this cluster Argo CD to
> hand each team its own."

<!-- time: 0 s command, about 30 s of talk (estimated) -->

### 2. Give a team a project (tabs 2 and 3)

Show tab 2: a `Project` called `namespace-application` and a `RoleBinding`
giving the group `application1-team` the `admin` role in it.

> "Two plain OpenShift objects in Git: a project, and admin rights for the
> team's group. Identity provider set-up is out of scope here, so the group is
> assumed to exist."

Create the Application (the same command as the README):

```bash
cat <<EOF | oc apply -f -
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: namespace-application-creation
  namespace: openshift-gitops
spec:
  destination:
    namespace: namespace-application
    server: https://kubernetes.default.svc
  project: default
  source:
    directory:
      recurse: false
    path: demo-deploying-segregated-gitops/namespace-application
    repoURL: https://github.com/andyrepton/managed-openshift-demos
    targetRevision: main
  syncPolicy:
    syncOptions:
    - CreateNamespace=false
    automated:
      prune: true
      selfHeal: true
EOF
```

Switch to tab 1: the Application appears straight away, but Argo CD takes
about 50 s to start the first sync and about 85 s in total to reach **Synced**
and **Healthy** (it shows **OutOfSync** / **Missing**, then **OutOfSync** /
**Healthy** on the way). Talk through the two files in tab 2 while it runs.
Then show the result:

```bash
# namespace-application-creation   Synced   Healthy
oc get applications -n openshift-gitops

# namespace-application   Active
oc get project namespace-application

# namespace-application   ClusterRole/admin
oc get rolebinding namespace-application -n namespace-application
```

<!-- time: 85 s command (apply to Synced and Healthy, measured 2026-12-11; the three checks take under 1 s), about 15 s of talk beyond the wait (estimated) -->

### 3. Give a team its own Argo CD (tabs 2 and 3)

Show `application1-project/argocd.yaml` in tab 2.

> "An Argo CD instance is just another OpenShift resource. So the same pattern,
> one more file, and the team gets a GitOps engine of its own, inside its own
> project."

```bash
cat <<EOF | oc apply -f -
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: application1-project
  namespace: openshift-gitops
spec:
  destination:
    namespace: application1-project
    server: https://kubernetes.default.svc
  project: default
  source:
    directory:
      recurse: false
    path: demo-deploying-segregated-gitops/application1-project
    repoURL: https://github.com/andyrepton/managed-openshift-demos
    targetRevision: main
  syncPolicy:
    syncOptions:
    - CreateNamespace=false
    automated:
      prune: true
      selfHeal: true
EOF
```

Switch to tab 1 and open **application1-project**: the project, the
RoleBinding and the `ArgoCD` resource appear in the tree once the first sync
runs, about 45 s after the `oc apply`.

<!-- time: 44 s command (apply until the ArgoCD resource exists, measured 2026-12-11), about 15 s of talk (estimated) -->

### 4. Wait for the team's Argo CD, and talk over it (tab 3)

`oc wait` fails straight away with `NotFound` if the `ArgoCD` resource does not
exist yet, so the first line waits for it to appear (it did after 44 s on the
test run):

```bash
until oc get argocd application1-argocd -n application1-project >/dev/null 2>&1; do sleep 2; done
oc wait argocd/application1-argocd -n application1-project \
  --for=jsonpath='{.status.phase}'=Available --timeout=5m
```

Things to say while it starts (33 s on the test run, after the resource
appeared):

* Each team's Argo CD can only reach its own project, so a mistake in one
  team's repository stays in that team's namespace.
* Who can open it is ordinary OpenShift RBAC on the project: the RoleBinding
  you just saw.
* The platform team still owns the cluster Argo CD, and that one has
  cluster-admin. Keep its Applications pointed at repositories the platform
  team controls.

<!-- time: 33 s command (oc wait, measured 2026-12-11), talk fills the wait (estimated) -->

### 5. The team's own Argo CD (tab 3, then a new browser tab)

When the wait prints `condition met`:

```bash
# application1-argocd-server   application1-argocd-server-application1-project.apps.<cluster-domain>   /   application1-argocd-server   https   reencrypt/Redirect   None
oc get route -n application1-project application1-argocd-server

# Copies the admin password to the clipboard without showing it on screen (macOS).
oc get secret -n application1-project application1-argocd-cluster \
  -o jsonpath='{.data.admin\.password}' | base64 -d | pbcopy
```

Open `https://` plus the route's host in a new tab and log in as `admin` with
the password from the clipboard.

> "A second, empty Argo CD that belongs to this team alone. One central team,
> self-managed GitOps for everyone else, handed out from Git."

<!-- time: 1.5 s command (route 0.4 s, password copy 1.1 s, measured 2026-12-11), about 45 s of talk and browser login (estimated) -->

TODO(executor, console): log in to the team Argo CD in a browser as `admin`
with the copied password and confirm it shows an empty Applications page. On
the test run the route answered HTTP 200 and the password was 32 characters,
but the browser login was not tried.

## Questions you may get

| Question | Answer |
|:---|:---|
| Why not one Argo CD for everything? | It is simpler and uses fewer resources, but the blast radius is the whole cluster and teams can affect each other's work. Per-namespace instances limit both. |
| How would we do many teams at once? | The README suggests Kustomize to generate several team projects, and keeping the Application YAML in Git instead of using `oc apply`. |
| Quotas, network policies? | Not in this demo. The README lists them as next steps: add them to the team folder and the cluster Argo CD applies them with everything else. |
| Who is in `application1-team`? | Whoever your identity provider puts there. Configuring one is out of scope for this demo. |

## If something goes wrong

| Symptom | What to do on stage |
|:---|:---|
| An Application stays **OutOfSync** or **Unknown** | The cluster probably cannot reach GitHub. Show the files in tab 2 and explain what Argo CD would apply |
| The `oc wait` times out | Show the `ArgoCD` resource in tab 1 and move on to questions; check `oc get pods -n application1-project` afterwards |
| The team's Argo CD route does not load | Show the route output and the RoleBinding instead, and explain the access model |
| The password does not work | You may have pasted an older value: rerun the copy command from step 5 |

## After the talk

Run the README's [Clean Up](README.md#clean-up), so the next run starts with no
Applications and no projects. Deleting the Applications alone does not remove
what they created, which is why the Clean Up deletes the projects as well.
