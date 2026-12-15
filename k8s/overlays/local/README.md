# FlashcardApp on Docker Desktop

This local exercise extends the shared API base. It uses the image built for commit `9ea338db82bc`, two API replicas and one PostgreSQL 16 StatefulSet in `flashcard-local`. Both API Pods connect to the same database. The API and PostgreSQL Services are internal. Other Pods in the cluster may still reach them.

## Deploy and check

Use PowerShell 7.2 or later (pwsh), kubectl and a running Docker Desktop Linux AMD64 cluster with the standard storage class. The PostgreSQL digest targets Linux AMD64. From the repository root run

```powershell
kubectl --context docker-desktop get nodes
./k8s/overlays/local/Deploy.ps1
./k8s/overlays/local/Test.ps1
```

The deploy script checks the local context, creates the namespace if absent, validates the manifests against the server and creates credentials only on first use. It generates separate random passwords for the administrator and application role, passing them to kubectl over stdin. The API receives only its connection string. The SQL script runs when PostgreSQL initialises an empty data directory. Reapplying does not rotate existing credentials or update an existing database schema. Keep the Secret with the database and restrict access to it.

The smoke test temporarily forwards port 8081 to one API Pod via the Service. It checks the root, liveness and readiness responses and then closes its forward. For interactive use run

```powershell
kubectl --context docker-desktop -n flashcard-local port-forward --address 127.0.0.1 service/flashcardapp-api 8081:8080
```

Open http://127.0.0.1:8081/health/ready and stop the forward with Ctrl+C. Traffic distribution must be tested through the in-cluster Service DNS name `flashcardapp-api:8080`. Port forwarding selects a single Pod.

## Scale and restore

```powershell
kubectl --context docker-desktop -n flashcard-local scale deployment/flashcardapp-api --replicas=4
kubectl --context docker-desktop -n flashcard-local rollout status deployment/flashcardapp-api
kubectl --context docker-desktop -n flashcard-local get pods -o wide
kubectl --context docker-desktop -n flashcard-local get endpointslices
./k8s/overlays/local/Deploy.ps1
```

Reapplying restores two API replicas. A rolling update allows one extra Pod and requires the existing availability to be maintained. For a failed API rollout, inspect rollout history, use `kubectl --context docker-desktop -n flashcard-local rollout undo deployment/flashcardapp-api` if a known good revision exists, then reconcile the manifests with the working configuration. This only reverts the API Pod template.

## Limits

Readiness runs a database query. Liveness checks the API process independently. A database outage can leave both processes alive with no ready API endpoints. Readiness does not exercise all application operations.

The 1 GiB claim uses node-local storage. It can survive PostgreSQL Pod replacement on that node. This is a single database with no failover or backup. Do not delete the claim, namespace or cluster to restart a Pod. The local storage class can delete the underlying data. Do not increase PostgreSQL replicas to scale the API.
