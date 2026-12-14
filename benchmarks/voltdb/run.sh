#!/bin/bash
# Bash replica of benchmarks/voltdb/run-execution.ps1 for macOS/Linux hosts (no PowerShell).
# Usage: run.sh <tuned|generic> [datasets-comma-separated]
set -euo pipefail

PROFILE="${1:?Usage: run.sh <tuned|generic> [datasets]}"
DATASETS="${2:-retail-3788,catalog-10000,catalog-100000,schedule-10000,schedule-100000}"
FORKS=5
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

if [ "$PROFILE" = "generic" ]; then
  RESULTS=voltdb-generic-execution; PROJECT=kiara-voltdb-generic; PREPARE=prepare
elif [ "$PROFILE" = "tuned" ]; then
  RESULTS=voltdb-execution; PROJECT=kiara-voltdb-benchmark; PREPARE=tune
else
  echo "Invalid profile: $PROFILE" >&2; exit 1
fi
OUTPUT="$ROOT/benchmarks/target/$RESULTS"
export BENCHMARK_RESULTS_DIRECTORY="$OUTPUT"
JAR="$ROOT/benchmarks/target/kiara-lucene-benchmark-1.0-SNAPSHOT.jar"
JAR_HASH="$(shasum -a 256 "$JAR" | cut -d' ' -f1)"
if [ ! -f "$OUTPUT/measured-${JAR_HASH:0:8}.jar" ]; then cp "$JAR" "$OUTPUT/measured-${JAR_HASH:0:8}.jar"; fi
IFS=',' read -r -a DS_LIST <<< "$DATASETS"
COMPOSE=(docker compose -p "$PROJECT" -f "$ROOT/benchmarks/voltdb/compose.yaml")

cd "$ROOT"
"${COMPOSE[@]}" build worker

if [ ! -f "$OUTPUT/platform.json" ]; then
  mkdir -p "$OUTPUT"
  HOST_CPU="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'not reported')"
  SERVER_IMAGE_ID="$("${COMPOSE[@]}" images -q "${PROJECT}-voltdb" | head -1)"
  WORKER_IMAGE_ID="$("${COMPOSE[@]}" images -q "${PROJECT}-worker" | head -1)"
  JAR_HASH="$(shasum -a 256 benchmarks/target/kiara-lucene-benchmark-1.0-SNAPSHOT.jar | cut -d' ' -f1)"
  cat > "$OUTPUT/platform.json" <<EOF
{
  "recordedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "hostCpu": "$HOST_CPU",
  "dockerVersion": "$(docker version --format '{{.Server.Version}}')",
  "dockerKernel": "$(docker info --format '{{.KernelVersion}}')",
  "dockerOS": "$(docker info --format '{{.OperatingSystem}}')",
  "dockerCPUs": $(docker info --format '{{.NCPU}}'),
  "dockerMemoryBytes": $(docker info --format '{{.MemTotal}}'),
  "serverImageId": "$SERVER_IMAGE_ID",
  "workerImageId": "$WORKER_IMAGE_ID",
  "workerBase": "eclipse-temurin:21-jdk-jammy@sha256:4e61d0b3471137e239397789661f6adeaf8db9adcfae45916b22f628c8a32dc0",
  "serverBase": "eclipse-temurin:11-jre-jammy@sha256:0c567a8bd671331808b89a96976fabb305d57b123dec4fa62a20bfb89f2b32b9",
  "profile": "$PROFILE",
  "benchmarkJarSha256": "$JAR_HASH"
}
EOF
fi

# Fresh database + readiness gate
"${COMPOSE[@]}" rm --stop --force voltdb >/dev/null 2>&1 || true
"${COMPOSE[@]}" up -d voltdb
"${COMPOSE[@]}" run --rm --no-deps worker --phase ready

# Phase 1: tuning/preflight (voltdb only)
for ds in "${DS_LIST[@]}"; do
  if [ ! -f "$OUTPUT/$PREPARE-$ds.json" ]; then
    "${COMPOSE[@]}" run --rm --no-deps worker --phase "$PREPARE" --profile "$PROFILE" --engine voltdb \
      --dataset "$ds" --output "/results/$PREPARE-$ds.json"
  fi
done

# Phase 2: measurement; restart the server fresh before each voltdb trial, stop it for kiara trials
for ds in "${DS_LIST[@]}"; do
  [ -f "$OUTPUT/$PREPARE-$ds.json" ] || { echo "Missing frozen preflight results for $ds" >&2; exit 1; }
  for fork in $(seq 1 "$FORKS"); do
    if [ $((fork % 2)) -eq 1 ]; then ENGINES=(kiara voltdb); else ENGINES=(voltdb kiara); fi
    for engine in "${ENGINES[@]}"; do
      [ -f "$OUTPUT/$engine-$ds-$fork.json" ] && continue
      if [ "$engine" = "voltdb" ]; then
        "${COMPOSE[@]}" rm --stop --force voltdb >/dev/null 2>&1 || true
        "${COMPOSE[@]}" up -d voltdb
        "${COMPOSE[@]}" run --rm --no-deps worker --phase ready
      else
        "${COMPOSE[@]}" stop voltdb >/dev/null 2>&1 || true
      fi
      "${COMPOSE[@]}" run --rm --no-deps worker --phase measure --profile "$PROFILE" --engine "$engine" \
        --dataset "$ds" --fork "$fork" --tuning "/results/$PREPARE-$ds.json" \
        --output "/results/$engine-$ds-$fork.json"
    done
  done
done

# Phase 3: collection on the host
export JAVA_HOME="/opt/homebrew/Cellar/openjdk@25/25.0.5.1/libexec/openjdk.jdk/Contents/Home"
if [ "$RESULTS" = "voltdb-execution" ]; then
  RAW="benchmarks/voltdb-query-execution.json"; REPORT="docs/voltdb-query-execution.md"
else
  RAW="benchmarks/voltdb-untuned-comparison.json"; REPORT="docs/voltdb-untuned-comparison.md"
fi
"$JAVA_HOME/bin/java" -cp benchmarks/target/kiara-lucene-benchmark-1.0-SNAPSHOT.jar \
  com.kapoorlabs.benchmark.VoltExecutionBenchmark --collect "$OUTPUT" --datasets "$DATASETS" \
  --forks "$FORKS" --profile "$PROFILE" --output "$RAW" --report "$REPORT"
if [ "$PROFILE" = "generic" ]; then
  node benchmarks/voltdb/verify-generic.cjs "$RAW" "$REPORT" "$OUTPUT"
fi
"${COMPOSE[@]}" down >/dev/null 2>&1 || true
echo "COLLECTION COMPLETE: $RAW + $REPORT"