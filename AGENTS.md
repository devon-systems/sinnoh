# Sinnoh

Validate changes with `nix fmt`, `nix flake check`, `just check-k8s` (for `k8s/`), and `tofu -chdir=terraform plan` (for `terraform/`).
Comin reconciles hosts and Flux reconciles Kubernetes from `master`; never deploy, reconcile, or `kubectl apply` manually unless explicitly requested.
The B2 backend does not lock OpenTofu state; review every plan before applying and never run concurrent applies.
Edit secrets with `just sops-edit` and rekey after `keys/` changes with `just sops-rekey`.
