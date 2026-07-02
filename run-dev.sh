#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# ──  SET THESE TO YOUR ACTUAL REPO URLS  ──
GIT_ORG="johnehealthwares"   # ← CHANGE THIS to your GitHub org/username

COMPOSE_FILE="docker-compose.yml"
REPOS=(
  "rxsoft-backend"
  "rxsoft-admin-3"
  "conversation-engine"
  "healthcare-concepts"
  "healthcare-interoperability-switch"
  "rxsoft-lis-backend"
)

pull_repos() {
  for repo in "${REPOS[@]}"; do
    target="../$repo"
    if [ -d "$target/.git" ]; then
      echo "  Pulling $repo..."
      (cd "$target" && BRANCH=$(git rev-parse --abbrev-ref HEAD) && git pull origin "$BRANCH" --ff-only)
    else
      echo "  Cloning $repo..."
      git clone "git@github.com:$GIT_ORG/$repo.git" "$target" 2>/dev/null ||
        git clone "https://github.com/$GIT_ORG/$repo.git" "$target"
    fi
  done
}

if [ "$GIT_ORG" = "your-org" ]; then
  echo "ERROR: Set GIT_ORG at the top of $(basename "$0") to your GitHub org/username."
  exit 1
fi

usage() {
  echo "Usage: $0 [command] [service...]"
  echo ""
  echo "Commands:"
  echo "  start     Start services (no git pull — for cron)"
  echo "  up        Git pull + start services (default)"
  echo "  down      Stop and remove all containers"
  echo "  stop      Stop all/specific services (keep containers)"
  echo "  restart   Restart all/specific services"
  echo "  logs      Follow logs from all/specific services"
  echo "  ps        Show container status"
  echo "  pull      Git pull all repos only"
  echo "  build     Build images (no git pull)"
  echo ""
  echo "Env variables:"
  echo "  ENABLED_SERVICES  Space-separated list of services to start."
  echo "                    Default: all services."
  echo "                    Example: ENABLED_SERVICES=\"postgres mongodb rxsoft-backend\""
  echo ""
  echo "Examples:"
  echo "  $0                                                   Pull + start everything"
  echo "  $0 up rxsoft-backend                                 Start only backend"
  echo "  ENABLED_SERVICES=\"postgres rxsoft-backend\" $0        Start specific services"
  echo "  $0 start                                             Start without git pull (cron)"
  echo "  $0 stop rxsoft-backend                               Stop specific service"
  echo "  $0 down                                              Tear down everything"
  echo "  $0 logs rxsoft-admin                                 Follow admin logs"
  exit 1
}

cmd="${1:-up}"
shift 2>/dev/null || true

case "$cmd" in
  start)
    echo "Starting dev environment..."
    if [ -n "${ENABLED_SERVICES:-}" ] && [ $# -eq 0 ]; then
      # shellcheck disable=SC2086
      docker compose -f "$COMPOSE_FILE" up -d $ENABLED_SERVICES
    else
      docker compose -f "$COMPOSE_FILE" up -d "$@"
    fi
    echo "Started."
    ;;
  up)
    if [ $# -eq 0 ]; then
      echo "Pulling latest code..."
      pull_repos
    fi
    echo "Starting dev environment..."
    if [ -n "${ENABLED_SERVICES:-}" ] && [ $# -eq 0 ]; then
      # shellcheck disable=SC2086
      docker compose -f "$COMPOSE_FILE" up -d $ENABLED_SERVICES
    else
      docker compose -f "$COMPOSE_FILE" up -d "$@"
    fi
    echo "Done. Run '$0 logs' to follow output."
    ;;    
  down)
    docker compose -f "$COMPOSE_FILE" down "$@"
    ;;
  stop)
    docker compose -f "$COMPOSE_FILE" stop "$@"
    ;;
  restart)
    docker compose -f "$COMPOSE_FILE" restart "$@"
    ;;
  logs)
    docker compose -f "$COMPOSE_FILE" logs -f "$@"
    ;;
  ps)
    docker compose -f "$COMPOSE_FILE" ps
    ;;
  pull)
    pull_repos
    ;;
  build)
    docker compose -f "$COMPOSE_FILE" build "$@"
    ;;
  *)
    usage
    ;;
esac
