# FlashcardApp AWS K3s pilot

Use `stack.json` in CloudFormation in eu-north-1. Check the subnet has an active internet gateway route and sufficient addresses. Confirm that the selected controller security group, subnet and pilot VPC match. Resolve an Amazon-owned AL2023 x86-64 AMI and record the AMI ID. Verify the key pair before launch and set the UTC expiry tag to the agreed teardown time.

The template creates one c7i-flex.large control plane and two t3.small workers, 70 GiB of encrypted gp3 and one security group with only security group sources for ingress. The 10 GiB database volume belongs to Worker1. The expiry tag does not schedule deletion. Keep the private instance and volume inventory with the evidence tracker.

On the controller, use the exact private addresses from the stack outputs. Obtain each SSH host fingerprint independently from the corresponding EC2 system log and compare it before adding that host to the pilot known-hosts file. Use strict host checking and an approved SSH identity. Never store private keys, live inventory, admin kubeconfig or K3s tokens in Git. Run the playbook twice to verify the second run with the same configuration.

```sh
ansible-playbook --syntax-check -i inventory.example.ini site.yml
ansible-playbook -i /path/to/private-pilot-inventory.ini site.yml
```

After node verification, run prepare-storage.sh as root on Worker1 with the verified 10 GiB EBS volume ID. Run k8s/overlays/aws-pilot/deploy.sh as root on the pilot server with the repository Kustomize sources available. The extra device's Linux NVMe name can vary. Identify it by the verified EBS volume ID before using it. Check that the mounted filesystem is present before binding the PostgreSQL PV.

Collect operational evidence and export any test data needed before teardown. Confirm the stack name, resource IDs and deletion approval, then delete the dedicated stack and check EC2 and EBS for remaining pilot resources. Both root and database disks are configured for deletion on instance termination.
