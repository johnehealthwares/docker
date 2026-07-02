#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# ──  SET THESE TO YOUR ACTUAL REPO URLS  ──
GIT_ORG="your-org"   # ← CHANGE THIS to your GitHub org/username

COMPOSE_FILE="docker-compose.prod.yml"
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
  echo "  start     Start services (no git pull, no build — for cron)"
  echo "  up        Git pull + build + start (default)"
  echo "  build     Build/rebuild images only"
  echo "  down      Stop and remove all containers"
  echo "  stop      Stop all/specific services (keep containers)"
  echo "  restart   Restart all/specific services"
  echo "  logs      Follow logs from all/specific services"
  echo "  ps        Show container status"
  echo "  pull      Git pull all repos only"
  echo ""
  echo "Env variables:"
  echo "  ENABLED_SERVICES  Space-separated list of services to start."
  echo "                    Default: all services."
  echo "                    Example: ENABLED_SERVICES=\"postgres mongodb rxsoft-backend\""
  echo ""
  echo "Examples:"
  echo "  $0                                                   Pull + build + start everything"
  echo "  $0 up rxsoft-backend                                 Build + start only backend"
  echo "  ENABLED_SERVICES=\"postgres rxsoft-backend\" $0        Build + start specific services"
  echo "  $0 start                                             Start without build (cron)"
  echo "  $0 stop rxsoft-backend                               Stop specific service"
  echo "  $0 build                                              Rebuild all images"
  echo "  $0 down                                               Tear down everything"
  exit 1
}

cmd="${1:-up}"
shift 2>/dev/null || true

case "$cmd" in
  start)
    echo "Starting production environment..."
    if [ -n "${ENABLED_SERVICES:-}" ] && [ $# -eq 0 ]; then
      # shellcheck disable=SC2086
      docker compose -f "$COMPOSE_FILE" up -d $ENABLED_SERVICES
    else
      docker compose -f "$COMPOSE_FILE" up -d "$@"
    fi
    echo "Started."
    ;;
  up)
    echo "Pulling latest code..."
    pull_repos
    if [ -n "${ENABLED_SERVICES:-}" ] && [ $# -eq 0 ]; then
      echo "Building production images..."
      # shellcheck disable=SC2086
      docker compose -f "$COMPOSE_FILE" build $ENABLED_SERVICES
      echo "Starting production environment..."
      # shellcheck disable=SC2086
      docker compose -f "$COMPOSE_FILE" up -d $ENABLED_SERVICES
    else
      echo "Building production images..."
      docker compose -f "$COMPOSE_FILE" build "$@"
      echo "Starting production environment..."
      docker compose -f "$COMPOSE_FILE" up -d "$@"
    fi
    echo "Done. Run '$0 logs' to follow output."
    ;;    
  build)
    docker compose -f "$COMPOSE_FILE" build "$@"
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
  *)
    usage
    ;;
esac
