#!/bin/bash
# Run the playbook from a container instead of a local venv.
set -euo pipefail

usage() {
    cat <<'EOF'
Run os_cfg_playbook.yml with Ansible inside a Docker container.

Usage:
  ./os_cfg_container.sh --check [ansible-playbook args...]   # dry run
  ./os_cfg_container.sh --apply [ansible-playbook args...]   # make changes
  ./os_cfg_container.sh [-h | --help]

Modes (exactly one, must be the first argument):
  --check   Dry run: ansible-playbook --check --diff. Changes nothing.
  --apply   Real run: applies changes to the hosts.

Without a mode the script only prints this help and runs nothing.

Other args are passed as-is to ansible-playbook, e.g.:
  --tags TAG[,TAG]  Run only these tags. Available:
                    user_mgmnt|user, os_mgmnt|os, zfs|storage, samba,
                    k3s, argo|argocd, ssh, helm
  --skip-tags TAG   Skip these tags
  --diff            Show diffs (default in --check)
  -v / -vvv         Verbose output

Examples:
  ./os_cfg_container.sh --check                     # dry run, all roles
  ./os_cfg_container.sh --check --tags k3s          # dry run, one tag
  ./os_cfg_container.sh --apply --tags samba,os     # real run, two tags
  ./os_cfg_container.sh --apply                     # real run, everything

Environment:
  BWS_ACCESS_TOKEN  Bitwarden Secrets Manager token (required; read from .env)
  SSH_KEY           Private key mounted into the container
                    (default: ~/.ssh/id_ed25519)

Notes:
  - The image is built automatically on first run and whenever Dockerfile,
    requirements.txt or requirements.yml change.
  - At the "BECOME password:" prompt just press Enter if sudo is passwordless.
EOF
}

MODE="${1:-}"
case "$MODE" in
    --check) MODE_ARGS=(--check --diff) ;;
    --apply) MODE_ARGS=() ;;
    -h|--help) usage; exit 0 ;;
    "") usage; exit 1 ;;
    *)
        echo "ERROR: first argument must be --check or --apply (got: $MODE)." >&2
        echo "Run with --help for usage." >&2
        exit 1
        ;;
esac
shift

for arg in "$@"; do
    case "$arg" in
        --check|-C|--apply)
            echo "ERROR: give the mode only once, as the first argument." >&2
            exit 1
            ;;
    esac
done

cd "$(dirname "$0")"

IMAGE="home-infra-ansible:$(shasum requirements.txt requirements.yml Dockerfile | shasum | cut -c1-12)"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519}"

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "Building $IMAGE"
    docker build -t "$IMAGE" .
fi

if [ -f .env ]; then
    set -a
    # shellcheck source=.env
    source .env
    set +a
fi
if [ -z "${BWS_ACCESS_TOKEN:-}" ]; then
    echo "ERROR: BWS_ACCESS_TOKEN is not set (put it in .env)." >&2
    exit 1
fi

if [ "$MODE" = "--apply" ]; then
    echo ">>> APPLY: changes will be made on the hosts."
else
    echo ">>> CHECK: dry run, no changes will be made."
fi

TTY=()
[ -t 0 ] && TTY=(-it)

exec docker run --rm ${TTY[@]+"${TTY[@]}"} \
    -v "$PWD:/work" \
    -v "$SSH_KEY:/root/.ssh/id_ed25519:ro" \
    -e BWS_ACCESS_TOKEN \
    "$IMAGE" ansible-playbook -i os_cfg_inventory.yml os_cfg_playbook.yml \
    --ask-become-pass ${MODE_ARGS[@]+"${MODE_ARGS[@]}"} "$@"
