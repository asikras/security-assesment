# Runbook: adding or changing a secret

Owner: platform team. Last edited: March 2024.

1. The developer opens a ticket for the platform team with the service and the name of the secret.
2. The developer sends the value to a platform engineer in a direct chat message.
3. The platform engineer runs this from a laptop, with the cluster-admin kubeconfig:

       kubectl -n <namespace> create secret generic <service>-secrets \
         --from-literal=<KEY>=<value> --dry-run=client -o yaml | kubectl apply -f -

4. The platform engineer restarts the deployment so that the pods read the new value.
5. The platform engineer copies the value into the "prod secrets" note in the team password manager. All engineers can open that note.

Typical turnaround: 2 working days.
Rotation: on request. No request has been made so far.
