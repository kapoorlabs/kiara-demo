# **Kiara DB and SQLite: generic-index (untuned) in-memory read-execution comparison**

This experiment compares embedded Kiara with SQLite through Xerial JDBC, using the same five
retail/catalog/schedule fixtures and independent result oracle. It is a warm, synchronous,
single-connection read experiment, not a universal database ranking or a throughput benchmark.

[Raw trials, SQL, bound parameters, plans, VM bytecode and index inventories](../benchmarks/sqlite-untuned-comparison.json) |
[Reproduction](../benchmarks/sqlite/README.md) |
[Harness](../benchmarks/src/main/java/com/kapoorlabs/benchmark/SqliteBenchmark.java)

Generated: 2026-12-13T23:53:47.950988Z.

Versions: Kiara **2.0.17**, SQLite **3.53.4**, Xerial JDBC **3.53.4.0**; both workers use Java **21.0.12.1+1-LTS**.

Measured executable SHA-256: `6519504b48136bf4c9a232d4c1591cf5f43aeda5dc70bf064a9fd3e5ddfe6a3b`.

## Timing boundary and fairness

| Boundary | Kiara | SQLite |
| --- | --- | --- |
| Included | Search API and eager Java result-map creation | Prepared execution, all cursor steps, JDBC/JNI conversion, eager Java result-map creation, cursor closure |
| Prepared before timing | Conditions, projection, limit | SQL compilation and parameter binding |
| Excluded | Fixture/index construction, ID extraction, validation | Schema/loading/index setup, plan inspection, ID extraction, validation |
| Timed result shape | ID-only maps, or ID/CATEGORY/PRICE maps | Same map keys and Java container types |
| Storage | In-memory Kiara store | Private connection-local `:memory:` database; temporary work in memory |

Results are fully enumerated and consumed; there is no result cache, count-only shortcut,
or post-query filtering in Java. Both clocks use System.nanoTime in the same Java runtime.
A back-to-back timer pair is retained diagnostically and is not subtracted.
Equal map shapes do not mean identical allocation or conversion costs. SQLite necessarily pays
JNI/JDBC and cursor overhead; Kiara reconstructs values through its search API.
This is application-facing embedded execution with materialization, **not pure native SQL
execution, pure index traversal, CPU time, or a direct continuation of the VoltDB timing boundary**.

## SQLite physical design

SQLite uses typed scalar columns, indexed list-child rows, paired interval endpoints and
Kiara-compatible missing-value sentinels. This reuses the validated relational representation
and portable SQL compiler; it does not connect to VoltDB. Fixture numeric values lie within
exact binary64 integer range; interval endpoints are stored as 64-bit integers.

This is the explicitly defined **generic-index baseline**, not an index-free SQLite setup.
There are **26 indexes: 25 explicit plus one automatic primary-key index**:
17 generic scalar indexes, four scalar interval-bound indexes, and four list owner/text/number/
lower-first interval indexes. Scalar indexes retain IDs for covering scans, as in the tuned
experiment. None of the 11 workload-specific compound indexes or the extra upper-first
list interval index is created.

The original SQL compiler output is used for every query, with no alternative-candidate
generation, SQL performance selection, explicit ANALYZE, or PRAGMA optimize. A preflight
pass checks correctness and captures the one predetermined SQL/plan per query; its single
diagnostic sample is not warmup, tuning, or part of final measurements. The raw format's
`tuning` array contains these `prepare` records for schema compatibility, not tuning trials.
There is no tuning progress callback in this profile. SQL errors and correctness failures
abort. A separately disclosed wall-clock deadline is applied equally to both engines.

SQLite's normal planner and automatic_index remain enabled. The baseline retains the same
typed schema, prepared statements, temp_store=MEMORY and cache_size=-262144 (256-MiB
suggested page-cache target, not a total memory limit). Thus "untuned" means no manual
workload-specific tuning, **not SQLite defaults, unindexed storage, or a worst-case design**.
Prepared SQL, parameters, EXPLAIN QUERY PLAN, VM bytecode, schema, index inventory,
absence of ANALYZE statistics, and build versions are checked against preflight evidence.

**Deadline amendment:** after the original no-deadline preflight exposed extremely slow
SQLite exclusion plans, the user approved a 60-second per-invocation wall deadline for
both engines. It covers validation executions, warmup and measurement calls of timed
scenarios. A watchdog records QUERY_TIMEOUT, discards that scenario/trial's partial
timing samples, atomically checkpoints completed scenarios, and terminates that worker.
A fresh worker rebuilds the same data and resumes remaining scenarios; no query thread
is abandoned inside a reused database. Worker-incarnation counts are retained.
Timeout enforcement is subject to OS scheduling and is not an exact 60-second latency
measurement. Timeouts have no result count, usable latency, p50, or p95.
Compilation, fixture construction, oracle work and untimed typed-object checks are
outside this deadline. Watchdog scheduling overhead is present for successful calls too.
Preflight timeouts do not prevent five independent measured attempts for that query.
Ratios include only queries passing in every trial of both engines; the timeout table
below exposes excluded cases so that survivor-only ratios are not mistaken for full-workload
performance. Do not rank timeouts using a substituted 60-second sample.

The [tuned report](sqlite-comparison.md) is a separate historical experiment. Both engines
are rerun here. Different run times, host state and executables mean a difference between
the two reports is not an isolated causal measurement of index/tuning benefits.

## Trial protocol and correctness

Each trial starts a fresh Linux container/JVM and rebuilds its data outside timing. Engines run
sequentially, alternating order by trial, with reproducibly shuffled scenarios. Both use the
same pinned JDK image, four-CPU quota, 8-GiB container limit, and 1-4-GiB Java heap.
Native SQLite memory is outside the Java heap but inside the container limit. The shared,
virtualized host is not dedicated bare metal; scheduling and thermal state are uncontrolled.

Defaults: five trials per engine/dataset; at least ten warmup calls and 1,000 ms;
15-101 measured calls with a 3,000-ms wall acquisition budget. The minimum may exceed the budget
for expensive queries. Raw worker options retain any overrides. Both engines are rerun;
old Kiara measurements are not recycled after changing the executable or runtime configuration.

Only fully equivalent timed ID/projection queries enter the ratios. Known Kiara fractional-price
discrepancies must match the exact truncation model and are disclosed rather than called passes.
Limits may yield different valid subsets and are not aggregated. Typed Java objects are checked
but untimed. Keyword/prediction/spelling modes lack an equivalent adapter and are UNSUPPORTED for
both engines; this is not a statement that SQLite has no full-text capabilities.

## Summary

Ratios are **SQLite time / Kiara time**: above one favors Kiara, below one favors SQLite.
Per-query latency is the median of trial p50s; the dataset ratio is the unweighted geometric mean.
Intervals use 5,000 whole-trial percentile-bootstrap resamples with fixed seed 20261028.
They preserve within-trial query correlations, but are exploratory with only five trials.
They condition on this fixed workload, not other schemas, query mixes, hardware, or tuning choices.
Win counts and geometric ratios are neither total batch latency nor measured throughput.

**Post hoc win-count amendment:** on user request after measurement, total query wins now
include separately labeled deadline-completion wins. A query earns one such win only when
one engine has validated, comparable completed measurements in every trial and the other
times out in every trial. Mixed completion/timeout outcomes earn no deadline win.
These are completion-within-deadline outcomes, not measured p50 wins: a timeout means at
least one invocation exceeded the deadline during validation, warmup or sampling.
It does not establish that the losing engine's median exceeds 60 seconds, nor provide
a completed result to validate. No timeout latency is imputed; geometric ratios and their
intervals retain the original fully measured query set. Counts are per distinct query,
not per trial. This additional endpoint was not prespecified before the benchmark.

| Dataset | Equivalent queries | SQLite / Kiara | Exploratory 95% interval | Lower p50: Kiara / SQLite | Deadline wins: Kiara / SQLite | Total query wins: Kiara / SQLite |
| --- | ---: | ---: | --- | ---: | ---: | ---: |
| retail-3788 | 5 | 12.099x | 11.494-15.953x | 5 / 0 | 0 / 0 | 5 / 0 |
| catalog-10000 | 21 | 5.262x | 4.991-5.343x | 20 / 1 | 0 / 0 | 20 / 1 |
| catalog-100000 | 20 | 1.759x | 1.470-1.979x | 12 / 8 | 1 / 0 | 13 / 8 |
| schedule-10000 | 21 | 2.613x | 2.414-3.014x | 14 / 7 | 0 / 0 | 14 / 7 |
| schedule-100000 | 21 | 1.576x | 1.219-2.421x | 12 / 9 | 0 / 0 | 12 / 9 |

Evidence: 50 measured trials, 5 preflight passes (not tuning), 101 predetermined statements (1 timed out), 1005 timed scenario/trial entries, and 97119 raw execution samples.

KNOWN_DECIMAL_TRUNCATION: 40 scenario/trial entries; excluded from ratios.

UNSUPPORTED: 180 scenario/trial entries; excluded from ratios.

QUERY_TIMEOUT: 5 scenario/trial entries; excluded from ratios.

### Deadline outcomes (not latency measurements)

Configured deadline: 60000 ms per invocation. The 60-second protocol above describes the full run; worker options/configuration govern smoke overrides.

| Dataset | Query | Kiara timed-out trials | SQLite timed-out trials | Completion outcome | Latency-ratio eligibility |
| --- | --- | ---: | ---: | --- | --- |
| catalog-100000 | tags-exclude | 0/5 | 5/5 | Kiara deadline win | Excluded from latency ratio |

## Detailed results

Times below are microseconds. The displayed p95 is the median of trial p95s, not a pooled
percentile. With 15 calls, nearest-rank p95 is the maximum and is weak tail-latency evidence.
Use the unrounded raw values when inverting small ratios.

### retail-3788

3,788 genuine stock codes from the attributed UCI Online Retail projection used by the TypeScript report (CC BY 4.0); historical GBP prices, units sold and observed markets. SHA-256 08ee2f3bd9316c8f158c0dc78b00e171ee0302b6c3797d0aa1ea259d2f9d7253

Fixture SHA-256: `04e397cbe48dcf487b9dfbdb8e5e47e587ae6160fa1bd0115af29582525c6234`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **decimal-between-japan**: Japan AND historical unitPrice between GBP 1 and 2 | KNOWN_DECIMAL_TRUNCATION / PASS | 86 / 56 | 14.541 / 57.000 | 16.167 / 65.083 | 101 / 101 | n/a | generic-original-sql |
| **decimal-lt**: price LESS_THAN [0.20] | KNOWN_DECIMAL_TRUNCATION / PASS | 0 / 121 | 0.125 / 24.791 | 0.167 / 27.666 | 101 / 101 | n/a | generic-original-sql |
| **keyword-stem**: lanterns | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: candle holdr | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **markets-all**: tags CONTAINS_ALL [Japan, France] | PASS / PASS | 172 / 172 | 16.208 / 494.583 | 17.459 / 519.084 | 101 / 101 | 30.5147x | generic-original-sql |
| **markets-either**: tags CONTAINS_EITHER [Japan, Australia] | PASS / PASS | 706 / 706 | 65.125 / 265.750 | 72.084 / 280.291 | 101 / 101 | 4.0806x | generic-original-sql |
| **markets-not**: tags NOT_CONTAINS [United Kingdom] | PASS / PASS | 6 / 6 | 41.000 / 4638.292 | 46.750 / 4731.875 | 101 / 101 | 113.1291x | generic-original-sql |
| **one-edit-suggestion**: lanern | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: lant | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **projection**: tags CONTAINS_EITHER [Japan] | PASS / PASS | 215 / 215 | 22.708 / 153.750 | 26.583 / 162.208 | 101 / 101 | 6.7707x | generic-original-sql |
| **units-gte**: quantity GREATER_THAN_EQUAL [20000] | PASS / PASS | 18 / 18 | 1.625 / 4.417 | 2.042 / 5.209 | 101 / 101 | 2.7182x | generic-original-sql |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `units-gte`: Kiara 0.001625 ms; SQLite 0.004417 ms; SQLite/Kiara 2.718154.
  - Plan: `SEARCH r USING COVERING INDEX scalar_quantity (f_quantity_num>?)`.
- `markets-not`: Kiara 0.041000 ms; SQLite 4.638292 ms; SQLite/Kiara 113.129073.
  - Plan: `SEARCH v0 USING COVERING INDEX text_values (field=?)`.
  - Plan: `SEARCH r USING COVERING INDEX sqlite_autoindex_records_1 (id=?)`.
  - Plan: `USE TEMP B-TREE FOR GROUP BY`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 9.447x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### catalog-10000

10000 seeded synthetic product records: skewed status, regions, enum tiers, sale flags, nullable suppliers, stars, fractional prices, long view counters, varied tags/sizes and multi-word titles. Java Random seed 20261027; not the TypeScript generator's byte-identical rows.

Fixture SHA-256: `383a988f19108a3700f55a21303fa6fe4b1c88f1945e175c409b8a0134c27a13`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **and-three**: active status AND emea region AND Brand7 | PASS / PASS | 29 / 29 | 66.875 / 34.125 | 73.500 / 41.333 | 101 / 101 | 0.5103x | generic-original-sql |
| **boolean-sale**: on sale AND category3 | PASS / PASS | 129 / 129 | 27.041 / 305.291 | 29.708 / 327.459 | 101 / 101 | 11.2899x | generic-original-sql |
| **brand-equal**: brand EQUAL [BRAND7] | PASS / PASS | 189 / 189 | 12.709 / 59.500 | 15.083 / 68.916 | 101 / 101 | 4.6817x | generic-original-sql |
| **decimal-equal**: price EQUAL [19.99] | KNOWN_DECIMAL_TRUNCATION / PASS | 25 / 0 | 1.917 / 1.500 | 2.584 / 1.916 | 101 / 101 | n/a | generic-original-sql |
| **decimal-gte**: price GREATER_THAN_EQUAL [495.25] | KNOWN_DECIMAL_TRUNCATION / PASS | 101 / 99 | 7.750 / 30.333 | 9.375 / 36.000 | 101 / 101 | n/a | generic-original-sql |
| **decimal-lte**: price LESS_THAN_EQUAL [19.50] | KNOWN_DECIMAL_TRUNCATION / PASS | 294 / 282 | 22.959 / 87.584 | 26.375 / 98.541 | 101 / 101 | n/a | generic-original-sql |
| **enum-tier**: tier PRO AND status active | PASS / PASS | 2263 / 2263 | 285.459 / 989.208 | 337.875 / 1079.750 | 101 / 101 | 3.4653x | generic-original-sql |
| **keyword-discovery**: active emea | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-filtered**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-punctuation**: wireless, lamp! | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-stem**: chargers | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **limit-20**: status EQUAL [active] | PASS / PASS | 20 / 20 | 449.834 / 11.542 | 498.041 / 16.208 | 101 / 101 | n/a | generic-original-sql |
| **long-views**: serial GREATER_THAN [3004990000] | PASS / PASS | 23 / 23 | 2.166 / 11.042 | 2.542 / 15.959 | 101 / 101 | 5.0979x | generic-original-sql |
| **one-edit-suggestion**: keybord | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: wirel | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **projection**: brand EQUAL [Brand7] | PASS / PASS | 189 / 189 | 23.750 / 153.792 | 27.292 / 164.875 | 101 / 101 | 6.4755x | generic-original-sql |
| **region-in**: region EQUAL [emea, apac] | PASS / PASS | 4009 / 4009 | 290.584 / 1151.125 | 311.458 / 1242.292 | 101 / 101 | 3.9614x | generic-original-sql |
| **sizes-all**: sizes 9 AND 10 AND category3 | PASS / PASS | 29 / 29 | 24.250 / 277.084 | 26.125 / 288.792 | 101 / 101 | 11.4261x | generic-original-sql |
| **sizes-either**: size 13 AND region emea | PASS / PASS | 486 / 486 | 121.750 / 605.292 | 144.375 / 671.834 | 101 / 101 | 4.9716x | generic-original-sql |
| **stars-between**: quantity BETWEEN 2 and 3 | PASS / PASS | 4054 / 4054 | 372.250 / 1169.250 | 405.792 / 1247.250 | 101 / 101 | 3.1410x | generic-original-sql |
| **stars-gt**: quantity GREATER_THAN [4] | PASS / PASS | 2009 / 2009 | 176.916 / 570.667 | 195.000 / 619.166 | 101 / 101 | 3.2256x | generic-original-sql |
| **stars-gte**: quantity GREATER_THAN_EQUAL [4] | PASS / PASS | 3935 / 3935 | 366.792 / 1108.292 | 394.250 / 1180.083 | 101 / 101 | 3.0216x | generic-original-sql |
| **stars-lt**: quantity LESS_THAN [2] | PASS / PASS | 2011 / 2011 | 177.750 / 601.792 | 193.250 / 658.916 | 101 / 101 | 3.3856x | generic-original-sql |
| **stars-lte**: quantity LESS_THAN_EQUAL [2] | PASS / PASS | 4042 / 4042 | 369.709 / 1174.709 | 391.583 / 1287.292 | 101 / 101 | 3.1774x | generic-original-sql |
| **status-not-equal**: status NOT_EQUAL [archived] | PASS / PASS | 8000 / 8000 | 633.833 / 2382.542 | 687.375 / 2533.458 | 101 / 101 | 3.7589x | generic-original-sql |
| **supplier-known**: supplier known AND Brand7 | PASS / PASS | 175 / 175 | 44.208 / 75.459 | 49.209 / 83.209 | 101 / 101 | 1.7069x | generic-original-sql |
| **supplier-null**: supplier missing AND region emea | PASS / PASS | 195 / 195 | 41.750 / 174.000 | 46.416 / 187.166 | 101 / 101 | 4.1677x | generic-original-sql |
| **tags-all**: tags CONTAINS_ALL [wireless, premium] | PASS / PASS | 101 / 101 | 11.959 / 665.500 | 13.917 / 688.875 | 101 / 101 | 55.6485x | generic-original-sql |
| **tags-either**: tags CONTAINS_EITHER [gift, premium] | PASS / PASS | 2196 / 2196 | 255.375 / 1153.000 | 274.042 / 1227.541 | 101 / 101 | 4.5149x | generic-original-sql |
| **tags-either-null**: Brand7 AND tags missing or contain eco | PASS / PASS | 43 / 43 | 12.833 / 119.417 | 15.916 / 131.583 | 101 / 101 | 9.3055x | generic-original-sql |
| **tags-exclude**: active status AND tags exclude clearance | PASS / PASS | 6142 / 6142 | 40962.000 / 3993968.419 | 43576.584 / 4144239.627 | 70-74 / 15 | 97.5042x | generic-original-sql |
| **typed-results**: brand EQUAL [Brand7] | PASS / PASS | 189 / 189 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `and-three`: Kiara 0.066875 ms; SQLite 0.034125 ms; SQLite/Kiara 0.510280.
  - Plan: `SEARCH r USING INDEX scalar_brand (f_brand=?)`.
- `tags-exclude`: Kiara 40.962000 ms; SQLite 3993.968419 ms; SQLite/Kiara 97.504234.
  - Plan: `SEARCH r USING COVERING INDEX scalar_status (f_status=?)`.
  - Plan: `SEARCH v0 USING COVERING INDEX text_values (field=?)`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 5.102x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### catalog-100000

100000 seeded synthetic product records: skewed status, regions, enum tiers, sale flags, nullable suppliers, stars, fractional prices, long view counters, varied tags/sizes and multi-word titles. Java Random seed 20261027; not the TypeScript generator's byte-identical rows.

Fixture SHA-256: `cb4a74653fef3a19dabbff894b67aeb6986e7ad9b271489c68563e3ff6e8c5d4`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **and-three**: active status AND emea region AND Brand7 | PASS / PASS | 267 / 267 | 3167.791 / 455.750 | 3937.666 / 475.166 | 101 / 101 | 0.1439x | generic-original-sql |
| **boolean-sale**: on sale AND category3 | PASS / PASS | 1327 / 1327 | 583.167 / 5960.000 | 891.209 / 6329.958 | 101 / 101 | 10.2201x | generic-original-sql |
| **brand-equal**: brand EQUAL [BRAND7] | PASS / PASS | 1951 / 1951 | 189.791 / 583.333 | 211.250 / 636.708 | 101 / 101 | 3.0736x | generic-original-sql |
| **decimal-equal**: price EQUAL [19.99] | KNOWN_DECIMAL_TRUNCATION / PASS | 209 / 3 | 17.000 / 2.208 | 18.875 / 2.750 | 101 / 101 | n/a | generic-original-sql |
| **decimal-gte**: price GREATER_THAN_EQUAL [495.25] | KNOWN_DECIMAL_TRUNCATION / PASS | 991 / 950 | 102.292 / 287.625 | 112.833 / 345.375 | 101 / 101 | n/a | generic-original-sql |
| **decimal-lte**: price LESS_THAN_EQUAL [19.50] | KNOWN_DECIMAL_TRUNCATION / PASS | 2975 / 2869 | 446.000 / 828.584 | 555.584 / 932.083 | 101 / 101 | n/a | generic-original-sql |
| **enum-tier**: tier PRO AND status active | PASS / PASS | 23329 / 23329 | 10394.916 / 14387.833 | 11826.000 / 15857.291 | 101 / 101 | 1.3841x | generic-original-sql |
| **keyword-discovery**: active emea | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-filtered**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-punctuation**: wireless, lamp! | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-stem**: chargers | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **limit-20**: status EQUAL [active] | PASS / PASS | 20 / 20 | 17999.500 / 8.541 | 20696.416 / 10.959 | 101 / 101 | n/a | generic-original-sql |
| **long-views**: serial GREATER_THAN [3004990000] | PASS / PASS | 208 / 208 | 19.875 / 63.042 | 21.042 / 75.667 | 101 / 101 | 3.1719x | generic-original-sql |
| **one-edit-suggestion**: keybord | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: wirel | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **projection**: brand EQUAL [Brand7] | PASS / PASS | 1951 / 1951 | 328.208 / 1703.833 | 361.417 / 2154.958 | 101 / 101 | 5.1913x | generic-original-sql |
| **region-in**: region EQUAL [emea, apac] | PASS / PASS | 40009 / 40009 | 9249.417 / 11396.500 | 10035.209 / 12195.833 | 101 / 101 | 1.2321x | generic-original-sql |
| **sizes-all**: sizes 9 AND 10 AND category3 | PASS / PASS | 260 / 260 | 699.917 / 3134.167 | 741.917 / 3349.834 | 101 / 101 | 4.4779x | generic-original-sql |
| **sizes-either**: size 13 AND region emea | PASS / PASS | 4866 / 4866 | 4688.708 / 7212.042 | 5513.750 / 7545.500 | 101 / 101 | 1.5382x | generic-original-sql |
| **stars-between**: quantity BETWEEN 2 and 3 | PASS / PASS | 39960 / 39960 | 14387.583 / 11853.500 | 16207.583 / 12584.833 | 101 / 101 | 0.8239x | generic-original-sql |
| **stars-gt**: quantity GREATER_THAN [4] | PASS / PASS | 20122 / 20122 | 6278.959 / 5362.750 | 7652.959 / 5699.709 | 101 / 101 | 0.8541x | generic-original-sql |
| **stars-gte**: quantity GREATER_THAN_EQUAL [4] | PASS / PASS | 39805 / 39805 | 17442.666 / 10806.500 | 19846.667 / 11399.500 | 91-101 / 101 | 0.6195x | generic-original-sql |
| **stars-lt**: quantity LESS_THAN [2] | PASS / PASS | 20235 / 20235 | 6110.834 / 5770.958 | 7744.292 / 6144.792 | 101 / 101 | 0.9444x | generic-original-sql |
| **stars-lte**: quantity LESS_THAN_EQUAL [2] | PASS / PASS | 40131 / 40131 | 17947.333 / 11302.708 | 19858.708 / 12181.000 | 101 / 101 | 0.6298x | generic-original-sql |
| **status-not-equal**: status NOT_EQUAL [archived] | PASS / PASS | 80000 / 80000 | 25255.541 / 24048.958 | 27155.708 / 25125.958 | 101 / 101 | 0.9522x | generic-original-sql |
| **supplier-known**: supplier known AND Brand7 | PASS / PASS | 1774 / 1774 | 1809.792 / 923.500 | 2465.708 / 1133.917 | 101 / 101 | 0.5103x | generic-original-sql |
| **supplier-null**: supplier missing AND region emea | PASS / PASS | 1980 / 1980 | 1024.875 / 3663.417 | 1516.709 / 4562.833 | 101 / 101 | 3.5745x | generic-original-sql |
| **tags-all**: tags CONTAINS_ALL [wireless, premium] | PASS / PASS | 1048 / 1048 | 257.083 / 7802.791 | 281.667 / 8410.167 | 101 / 101 | 30.3513x | generic-original-sql |
| **tags-either**: tags CONTAINS_EITHER [gift, premium] | PASS / PASS | 21951 / 21951 | 11162.250 / 13157.125 | 13035.833 / 13914.250 | 101 / 101 | 1.1787x | generic-original-sql |
| **tags-either-null**: Brand7 AND tags missing or contain eco | PASS / PASS | 391 / 391 | 235.500 / 1347.584 | 285.208 / 1434.334 | 101 / 101 | 5.7222x | generic-original-sql |
| **tags-exclude**: active status AND tags exclude clearance | PASS / QUERY_TIMEOUT | 61996 / n/a | 1767375.584 / TIMEOUT 5/5 | 1825616.167 / TIMEOUT 5/5 | 15 / 0 | n/a | generic-original-sql |
| **typed-results**: brand EQUAL [Brand7] | PASS / PASS | 1951 / 1951 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `and-three`: Kiara 3.167791 ms; SQLite 0.455750 ms; SQLite/Kiara 0.143870.
  - Plan: `SEARCH r USING INDEX scalar_brand (f_brand=?)`.
- `tags-all`: Kiara 0.257083 ms; SQLite 7.802791 ms; SQLite/Kiara 30.351252.
  - Plan: `SEARCH v0 USING COVERING INDEX text_values (field=? AND text_value=?)`.
  - Plan: `SEARCH r USING COVERING INDEX sqlite_autoindex_records_1 (id=?)`.
  - Plan: `USE TEMP B-TREE FOR GROUP BY`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 1.726x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### schedule-10000

10000 seeded synthetic events: five event types, 12 cities, 40 venues, varied timestamps and date lists, capacities, age-band prefixes, duration lists, 20% missing seasons, closures and split booking intervals. Java Random seed 20261028.

Fixture SHA-256: `6e5b27872478957ea3152380c0eb705acb26179e3702441d3986a3e6d346575c`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **combined-four-fields**: concert AND city3 AND season July 15 AND capacity 250 | PASS / PASS | 18 / 18 | 1747.042 / 484.500 | 2110.708 / 923.000 | 101 / 101 | 0.2773x | generic-original-sql |
| **date-between**: city3 AND dates in March | PASS / PASS | 70 / 70 | 335.041 / 140.375 | 460.125 / 225.667 | 101 / 101 | 0.4190x | generic-original-sql |
| **date-equal**: date EQUAL [2026-03-15] | PASS / PASS | 33 / 33 | 3.250 / 11.875 | 3.792 / 13.834 | 101 / 101 | 3.6538x | generic-original-sql |
| **date-gt**: date GREATER_THAN [2026-12-29] | PASS / PASS | 46 / 46 | 4.292 / 15.125 | 5.375 / 18.042 | 101 / 101 | 3.5240x | generic-original-sql |
| **date-range**: season includes July 15 AND tour | PASS / PASS | 374 / 374 | 15415.083 / 621.042 | 15948.917 / 1284.750 | 101 / 101 | 0.0403x | generic-original-sql |
| **date-range-list**: windows CONTAINS_EITHER [2026-12-25] | PASS / PASS | 93 / 93 | 14.750 / 337.958 | 20.042 / 406.833 | 101 / 101 | 22.9124x | generic-original-sql |
| **date-range-null**: window EQUAL [null] | PASS / PASS | 2000 / 2000 | 347.333 / 637.958 | 1857.042 / 733.750 | 101 / 101 | 1.8367x | generic-original-sql |
| **dates-all**: dates CONTAINS_ALL [2026-04-11, 2026-07-20] | PASS / PASS | 17 / 17 | 3.916 / 349.792 | 4.667 / 436.708 | 101 / 101 | 89.3238x | generic-original-sql |
| **dates-either**: open date pool[10] AND concert | PASS / PASS | 110 / 110 | 26.209 / 501.791 | 33.292 / 566.875 | 101 / 101 | 19.1458x | generic-original-sql |
| **datetime-range**: timeWindow CONTAINS_EITHER [2026-04-01 09:30:00] | PASS / PASS | 871 / 871 | 141.042 / 355.000 | 220.458 / 407.416 | 101 / 101 | 2.5170x | generic-original-sql |
| **datetime-range-list-all**: timeWindows CONTAINS_ALL [2026-04-01 10:00:00, 2026-04-01 14:00:00] | PASS / PASS | 871 / 871 | 139.417 / 1858.583 | 325.875 / 1987.834 | 101 / 101 | 13.3311x | generic-original-sql |
| **limit-20**: category EQUAL [concert] | PASS / PASS | 20 / 20 | 105.875 / 8.125 | 140.166 / 9.833 | 101 / 101 | n/a | generic-original-sql |
| **prefix-range**: age band includes AA21 AND city3 | PASS / PASS | 280 / 280 | 6730.708 / 773.792 | 7127.875 / 2089.208 | 101 / 101 | 0.1150x | generic-original-sql |
| **range-all**: band CONTAINS_ALL [100, 900] | PASS / PASS | 445 / 445 | 1282.917 / 226.791 | 1857.750 / 263.333 | 101 / 101 | 0.1768x | generic-original-sql |
| **range-equal**: band EQUAL [100-200] | PASS / PASS | 48 / 48 | 5.458 / 16.125 | 6.417 / 20.542 | 101 / 101 | 2.9544x | generic-original-sql |
| **range-list-all**: bands CONTAINS_ALL [20, 170] | PASS / PASS | 1232 / 1232 | 286.125 / 5409.250 | 940.125 / 5772.125 | 101 / 101 | 18.9052x | generic-original-sql |
| **range-list-point**: duration includes 125 AND city3 | PASS / PASS | 284 / 284 | 281.708 / 347079.334 | 431.834 / 352379.875 | 101 / 15 | 1232.0535x | generic-original-sql |
| **range-not**: bands NOT_CONTAINS [125] | PASS / PASS | 6793 / 6793 | 6892.208 / 9304.167 | 8180.583 / 10300.500 | 101 / 101 | 1.3500x | generic-original-sql |
| **range-point**: capacity includes 250 AND expo | PASS / PASS | 948 / 948 | 3998.084 / 1501.125 | 4935.541 / 3147.708 | 101 / 101 | 0.3755x | generic-original-sql |
| **timestamp-window**: start time June 1, 08:00 inclusive to 12:00 exclusive | PASS / PASS | 7 / 7 | 370.375 / 3.792 | 1626.417 / 4.375 | 101 / 101 | 0.0102x | generic-original-sql |
| **timestamps-all**: timestamps CONTAINS_ALL [2026-02-20 10:00:00, 2026-04-11 10:00:00] | PASS / PASS | 23 / 23 | 6.709 / 351.792 | 12.958 / 392.583 | 101 / 101 | 52.4358x | generic-original-sql |
| **timestamps-either**: session pool[5] AND city3 | PASS / PASS | 53 / 53 | 21.000 / 217.625 | 23.125 / 242.375 | 101 / 101 | 10.3631x | generic-original-sql |
| **typed-results**: region EQUAL [venue3] | PASS / PASS | 239 / 239 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `timestamp-window`: Kiara 0.370375 ms; SQLite 0.003792 ms; SQLite/Kiara 0.010238.
  - Plan: `SEARCH r USING COVERING INDEX scalar_timestamp (f_timestamp_num>? AND f_timestamp_num<?)`.
- `range-list-point`: Kiara 0.281708 ms; SQLite 347.079334 ms; SQLite/Kiara 1232.053524.
  - Plan: `SEARCH r USING COVERING INDEX scalar_brand (f_brand=?)`.
  - Plan: `SEARCH v0 USING COVERING INDEX range_values (field=? AND prefix=? AND lower_bound<?)`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 2.530x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### schedule-100000

100000 seeded synthetic events: five event types, 12 cities, 40 venues, varied timestamps and date lists, capacities, age-band prefixes, duration lists, 20% missing seasons, closures and split booking intervals. Java Random seed 20261028.

Fixture SHA-256: `c5665efceaaa727ba5404e8fa9482139c56ea1712b6aa59ce3bb4bcd30bf8d03`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **combined-four-fields**: concert AND city3 AND season July 15 AND capacity 250 | PASS / PASS | 173 / 173 | 64146.709 / 19909.625 | 65737.583 / 21787.042 | 45-57 / 101 | 0.3104x | generic-original-sql |
| **date-between**: city3 AND dates in March | PASS / PASS | 735 / 735 | 7874.542 / 4526.625 | 9707.709 / 6254.541 | 101 / 101 | 0.5748x | generic-original-sql |
| **date-equal**: date EQUAL [2026-03-15] | PASS / PASS | 279 / 279 | 26.542 / 84.709 | 27.750 / 95.792 | 101 / 101 | 3.1915x | generic-original-sql |
| **date-gt**: date GREATER_THAN [2026-12-29] | PASS / PASS | 525 / 525 | 54.625 / 164.292 | 63.166 / 193.250 | 101 / 101 | 3.0076x | generic-original-sql |
| **date-range**: season includes July 15 AND tour | PASS / PASS | 4064 / 4064 | 1135102.709 / 9591.459 | 1144740.709 / 11616.583 | 15 / 101 | 0.0084x | generic-original-sql |
| **date-range-list**: windows CONTAINS_EITHER [2026-12-25] | PASS / PASS | 1022 / 1022 | 177.792 / 4058.959 | 341.292 / 4594.750 | 101 / 101 | 22.8298x | generic-original-sql |
| **date-range-null**: window EQUAL [null] | PASS / PASS | 20000 / 20000 | 21772.542 / 6130.125 | 22971.917 / 6612.833 | 101 / 101 | 0.2816x | generic-original-sql |
| **dates-all**: dates CONTAINS_ALL [2026-04-11, 2026-07-20] | PASS / PASS | 187 / 187 | 76.792 / 4325.000 | 88.125 / 4494.458 | 101 / 101 | 56.3210x | generic-original-sql |
| **dates-either**: open date pool[10] AND concert | PASS / PASS | 1083 / 1083 | 563.417 / 5829.917 | 2615.333 / 6060.667 | 101 / 101 | 10.3474x | generic-original-sql |
| **datetime-range**: timeWindow CONTAINS_EITHER [2026-04-01 09:30:00] | PASS / PASS | 8262 / 8262 | 8762.916 / 3250.208 | 9371.125 / 3415.125 | 101 / 101 | 0.3709x | generic-original-sql |
| **datetime-range-list-all**: timeWindows CONTAINS_ALL [2026-04-01 10:00:00, 2026-04-01 14:00:00] | PASS / PASS | 8262 / 8262 | 8751.708 / 17424.083 | 9441.333 / 18566.542 | 101 / 101 | 1.9909x | generic-original-sql |
| **limit-20**: category EQUAL [concert] | PASS / PASS | 20 / 20 | 7804.791 / 8.042 | 9060.417 / 9.625 | 101 / 101 | n/a | generic-original-sql |
| **prefix-range**: age band includes AA21 AND city3 | PASS / PASS | 2836 / 2836 | 180673.083 / 29217.875 | 184100.083 / 30303.542 | 16-21 / 86-101 | 0.1617x | generic-original-sql |
| **range-all**: band CONTAINS_ALL [100, 900] | PASS / PASS | 4481 / 4481 | 29977.417 / 2079.833 | 32839.667 / 2339.583 | 83-101 / 101 | 0.0694x | generic-original-sql |
| **range-equal**: band EQUAL [100-200] | PASS / PASS | 495 / 495 | 60.709 / 158.041 | 76.417 / 180.250 | 101 / 101 | 2.6033x | generic-original-sql |
| **range-list-all**: bands CONTAINS_ALL [20, 170] | PASS / PASS | 12594 / 12594 | 17877.000 / 79058.917 | 18885.292 / 82880.375 | 101 / 36-54 | 4.4224x | generic-original-sql |
| **range-list-point**: duration includes 125 AND city3 | PASS / PASS | 2547 / 2547 | 9977.417 / 32228918.182 | 11053.875 / 32584817.682 | 101 / 15 | 3230.1865x | generic-original-sql |
| **range-not**: bands NOT_CONTAINS [125] | PASS / PASS | 68803 / 68803 | 81582.459 / 174221.708 | 84551.209 / 180007.958 | 35-58 / 17-30 | 2.1355x | generic-original-sql |
| **range-point**: capacity includes 250 AND expo | PASS / PASS | 9294 / 9294 | 67927.042 / 46925.291 | 70777.458 / 48815.000 | 37-64 / 63-101 | 0.6908x | generic-original-sql |
| **timestamp-window**: start time June 1, 08:00 inclusive to 12:00 exclusive | PASS / PASS | 77 / 77 | 13170.333 / 25.458 | 14801.500 / 30.708 | 101 / 101 | 0.0019x | generic-original-sql |
| **timestamps-all**: timestamps CONTAINS_ALL [2026-02-20 10:00:00, 2026-04-11 10:00:00] | PASS / PASS | 214 / 214 | 88.042 / 4221.958 | 113.333 / 4436.041 | 101 / 101 | 47.9539x | generic-original-sql |
| **timestamps-either**: session pool[5] AND city3 | PASS / PASS | 461 / 461 | 385.542 / 2385.125 | 2039.417 / 2512.875 | 101 / 101 | 6.1864x | generic-original-sql |
| **typed-results**: region EQUAL [venue3] | PASS / PASS | 2577 / 2577 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `timestamp-window`: Kiara 13.170333 ms; SQLite 0.025458 ms; SQLite/Kiara 0.001933.
  - Plan: `SEARCH r USING COVERING INDEX scalar_timestamp (f_timestamp_num>? AND f_timestamp_num<?)`.
- `range-list-point`: Kiara 9.977417 ms; SQLite 32228.918182 ms; SQLite/Kiara 3230.186548.
  - Plan: `SEARCH r USING COVERING INDEX scalar_brand (f_brand=?)`.
  - Plan: `SEARCH v0 USING COVERING INDEX range_values (field=? AND prefix=? AND lower_bound<?)`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 1.502x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

## Interpretation and publication limits

The measured comparison is query-specific. Native SQL plans and candidate measurements can
explain plausible mechanisms, but no CPU profiles prove particular bottlenecks. A SCAN in
a plan can be appropriate for broad predicates; index existence does not prove effective use.
Conversely, small output can hide large intermediate candidate sets or aggregation.
Large individual ratios should identify paths to investigate, not become a database-wide headline.

Ratios near one, especially intervals overlapping one, are not decisive wins. Workload-weighted
application latency may rank engines differently from an equal-query geometric mean.
The fixed Kiara timestamp-window formulation uses two predicates rather than a separately tuned
BETWEEN rewrite; conclusions apply to the tested forms.

This experiment does not measure file-backed SQLite, disk I/O, cold-cache behavior, persistent
durability, concurrent readers/writers, transactional write throughput, database build performance,
memory-efficiency rankings, or distributed operation. Untimed build durations in raw evidence are
diagnostic setup costs, not an independently controlled build benchmark.
A standalone harness and shared virtualized host are not substitutes for independent replication
on dedicated hardware before making broad academic claims.

## Sources

- [SQLite in-memory databases](https://www.sqlite.org/inmemorydb.html)
- [SQLite query planner](https://www.sqlite.org/queryplanner.html)
- [EXPLAIN QUERY PLAN](https://www.sqlite.org/eqp.html)
- [ANALYZE](https://www.sqlite.org/lang_analyze.html)
- [Xerial JDBC pinned release](https://github.com/xerial/sqlite-jdbc/releases/tag/3.53.4.0)
- [Retail fixture attribution](../benchmarks/src/main/resources/README-retail.md)
