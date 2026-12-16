# Jenkins Kubernetes promotion

Use a manual Pipeline from SCM with the script path `Jenkinsfile.promote-kubernetes`. Pick the reviewed promotion branch. Leave source polling and webhooks off. The production pipeline and Compose deployment job have separate entry points.

Enter the commit tag and manifest digest from a successful CI build. Record the independently verified passing build in `tested-releases.txt` through normal code review. This interim approval mechanism works while the main pipeline stays unchanged. The job checks that Docker Hub still resolves the tag to the approved digest, then passes the same digest to both clusters. A staging failure prevents AWS promotion.

## Provisioning Jenkins access

Apply `rbac.yaml` independently to `flashcard-local` (Docker Desktop) and `flashcard-aws` (AWS pilot). Kubernetes RBAC allows GET and PATCH for the named API Deployment and GET on its Service proxy. It allows no Secret or PostgreSQL access. This Role can patch other fields of the named Deployment, so keep job editing and execution restricted.

Use a checksum-verified compatible Linux kubectl. The job expects private files owned by the Jenkins process under `$HOME/flashcard-kubernetes` (directory mode 0700, kubeconfigs and trust data mode 0600). Provide `kubectl`, kubeconfigs `staging` and `aws`, `controller_known_hosts` with independently verified SSH keys, and `pilot_server` with the private address of the approved API server. For staging, route Docker Desktop's Kubernetes port via `host.docker.internal` and check the certificate against the original loopback identity and cluster CA. For AWS, use `https://127.0.0.1:16443`, the pilot API server's private TLS identity and its CA. Set the corresponding namespace in each context.

Use independently minted short-lived tokens for the Promotion ServiceAccount. Refresh near expiry and keep tokens out of Git and console logs. The AWS stage uses the established Jenkins EC2 SSH credential, the controller host configuration and a loopback tunnel with strict SSH host-key checks. Use of the same operating system account by other trusted jobs means directory modes do not isolate credentials between those jobs.

## Failure and recovery

If the current image already matches the requested digest, the job verifies readiness without replacing Pods. Otherwise it updates the Deployment and waits until Kubernetes has observed the revision and all desired replicas are updated and available. It then checks the root, liveness and database readiness routes via the named Service. On an observed rollout or smoke check failure after a change, it attempts to restore the prior digest. Image checks in the patch protect against overwriting a competing image change. Confirm the prior digest and rerun deployment verification if the job is interrupted or rollback cannot be verified.

No database assets, namespace settings or network settings are promoted. Before enabling CI-triggered promotion, wire a reviewed upstream artifact carrying the tested commit and digest into the job and agree the change to the live pipeline.
