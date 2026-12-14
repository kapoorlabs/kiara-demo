#!/bin/bash
# Bash replica of benchmarks/sqlite/run.ps1 for macOS/Linux hosts (no PowerShell).
# Usage: run.sh <tuned|generic> [datasets-comma-separated]
set -euo pipefail

PROFILE="${1:?Usage: run.sh <tuned|generic> [datasets]}"
DATASETS="${2:-retail-3788,catalog-10000,catalog-100000,schedule-10000,schedule-100000}"
FORKS=5
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

if [ "$PROFILE" = "generic" ]; then
  RESULTS=sqlite-generic-execution; PREPARE=prepare; TIMEOUT_ARGS=(--query-timeout-ms 60000)
elif [ "$PROFILE" = "tuned" ]; then
  RESULTS=sqlite-execution; PREPARE=tune; TIMEOUT_ARGS=()
else
  echo "Invalid profile: $PROFILE" >&2; exit 1
fi
IMAGE="kiara-sqlite-benchmark:$PROFILE"
OUTPUT="$ROOT/benchmarks/target/$RESULTS"
IFS=',' read -r -a DS_LIST <<< "$DATASETS"

cd "$ROOT"
docker build -f benchmarks/sqlite/Dockerfile -t "$IMAGE" benchmarks
mkdir -p "$OUTPUT"

if [ ! -f "$OUTPUT/platform.json" ]; then
  HOST_CPU="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'not reported')"
  DOCKER_CPUS="$(docker info --format '{{.NCPU}}')"
  DOCKER_MEM="$(docker info --format '{{.MemTotal}}')"
  IMAGE_ID="$(docker image inspect "$IMAGE" --format '{{.Id}}')"
  cat > "$OUTPUT/platform.json" <<EOF
{
  "recordedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "hostCpu": "$HOST_CPU",
  "dockerVersion": "$(docker version --format '{{.Server.Version}}')",
  "dockerKernel": "$(docker info --format '{{.KernelVersion}}')",
  "dockerOS": "$(docker info --format '{{.OperatingSystem}}')",
  "dockerCPUs": $DOCKER_CPUS,
  "dockerMemoryBytes": $DOCKER_MEM,
  "workerImageId": "$IMAGE_ID",
  "workerBase": "eclipse-temurin:21-jdk-jammy@sha256:4e61d0b3471137e239397789661f6adeaf8db9adcfae45916b22f628c8a32dc0",
  "cpuQuota": 4,
  "memoryBytes": 7516192768,
  "network": "none",
  "datasets": [$(printf '"%s",' "${DS_LIST[@]}" | sed 's/,$//')],
  "forks": $FORKS,
  "profile": "$PROFILE",
  "queryTimeoutMs": $( [ "$PROFILE" = "generic" ] && echo 60000 || echo 0 )
}
EOF
fi

worker() {
  local -a args=("$@")
  local previous_timeouts=0 code
  while true; do
    set +e
    docker run --rm --network none --cpus 4 --memory 7g --memory-swap 7g \
      --mount "type=bind,source=$OUTPUT,target=/results" "$IMAGE" "${args[@]}"
    code=$?
    set -e
    if [ "$code" -eq 124 ] && [ "$PROFILE" = "generic" ]; then
      local out_arg="" checkpoint="" timeouts
      for i in "${!args[@]}"; do
        if [ "${args[$i]}" = "--output" ]; then out_arg="${args[$((i+1))]}"; fi
      done
      checkpoint="$OUTPUT/$(basename "$out_arg").checkpoint.json"
      timeouts="$(python3 -c "import json,sys;d=json.load(open('$checkpoint'));print(sum(1 for o in d['observations'] if o['query']['validation']['status']=='QUERY_TIMEOUT'))")"
      if [ "$timeouts" -le "$previous_timeouts" ] || [ "$timeouts" -gt 100 ]; then
        echo "Deadline restart made no progress" >&2; exit 1
      fi
      previous_timeouts="$timeouts"
      echo "Restarting fresh worker after recorded deadline ($timeouts timed-out scenarios)"
    elif [ "$code" -ne 0 ]; then
      echo "Docker worker failed ($code): ${args[*]}" >&2; exit "$code"
    else
      return 0
    fi
  done
}

# Phase 1: tuning/preflight (sqlite only)
for ds in "${DS_LIST[@]}"; do
  if [ ! -f "$OUTPUT/$PREPARE-$ds.json" ]; then
    worker --phase "$PREPARE" --profile "$PROFILE" --engine sqlite --dataset "$ds" \
      --output "/results/$PREPARE-$ds.json" "${TIMEOUT_ARGS[@]+"${TIMEOUT_ARGS[@]}"}"
  fi
done

# Phase 2: measurement, 5 forks x 2 engines per dataset, alternating start order
for ds in "${DS_LIST[@]}"; do
  [ -f "$OUTPUT/$PREPARE-$ds.json" ] || { echo "Missing preflight/tuning: $ds" >&2; exit 1; }
  for fork in $(seq 1 "$FORKS"); do
    if [ $((fork % 2)) -eq 1 ]; then ENGINES=(kiara sqlite); else ENGINES=(sqlite kiara); fi
    for engine in "${ENGINES[@]}"; do
      [ -f "$OUTPUT/$engine-$ds-$fork.json" ] && continue
      worker --phase measure --profile "$PROFILE" --engine "$engine" --dataset "$ds" --fork "$fork" \
        --tuning "/results/$PREPARE-$ds.json" --output "/results/$engine-$ds-$fork.json" "${TIMEOUT_ARGS[@]+"${TIMEOUT_ARGS[@]}"}"
    done
  done
done

# Phase 3: collection on the host
export JAVA_HOME="/opt/homebrew/Cellar/openjdk@25/25.0.5.1/libexec/openjdk.jdk/Contents/Home"
if [ "$RESULTS" = "sqlite-execution" ]; then
  RAW="benchmarks/sqlite-comparison.json"; REPORT="docs/sqlite-comparison.md"
else
  RAW="benchmarks/sqlite-untuned-comparison.json"; REPORT="docs/sqlite-untuned-comparison.md"
fi
"$JAVA_HOME/bin/java" -cp benchmarks/target/kiara-lucene-benchmark-1.0-SNAPSHOT.jar \
  com.kapoorlabs.benchmark.SqliteBenchmark --collect "$OUTPUT" --datasets "$DATASETS" \
  --profile "$PROFILE" --forks "$FORKS" --output "$RAW" --report "$REPORT" "${TIMEOUT_ARGS[@]+"${TIMEOUT_ARGS[@]}"}"
echo "COLLECTION COMPLETE: $RAW + $REPORT"