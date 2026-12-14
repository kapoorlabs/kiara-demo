# **Kiara DB and SQLite: tuned in-memory read-execution comparison**

This experiment compares embedded Kiara with SQLite through Xerial JDBC, using the same five
retail/catalog/schedule fixtures and independent result oracle. It is a warm, synchronous,
single-connection read experiment, not a universal database ranking or a throughput benchmark.

[Raw trials, SQL, bound parameters, plans, VM bytecode and index inventories](../benchmarks/sqlite-comparison.json) |
[Reproduction](../benchmarks/sqlite/README.md) |
[Harness](../benchmarks/src/main/java/com/kapoorlabs/benchmark/SqliteBenchmark.java)

Generated: 2026-12-13T20:38:50.182869Z.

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

## Workload-specific tuning

Scalar indexes include result IDs for covering scans. Compound indexes cover tested conjunctions;
interval indexes include lower/upper endpoints, and child indexes cover text, number, owner,
and interval lookups. The exact DDL and key order are retained, not inferred from index names.
A full ANALYZE runs after loading and index construction. Automatic indexing remains enabled.
temp_store=MEMORY and cache_size=-262144 (a 256-MiB suggested page-cache target) are recorded;
this is not a 256-MiB total memory limit. Other journal/synchronous settings are recorded,
not presented as evidence of persistent-database durability.

Alternatives include indexed joins, direct list/IN queries, correlated EXISTS/NOT EXISTS,
set difference, and indexed set intersections where applicable. All interval predicates refer
to paired endpoints of the same child row. Every successful candidate must pass the full oracle.
Each candidate gets at least ten calls/500 ms warmup and 21 timing samples. Candidate order is
reproducibly shuffled. The lowest median is frozen per dataset/query before measurement.
A tuning-only progress callback checks a ten-second SQL deadline every 10,000 VM instructions;
explicit deadline interruptions are retained as failed candidates and cannot win. Its overhead
can affect tuning choice; the callback is removed for final measurement.
Other SQL errors and incorrect results abort. The selected SQL, bound parameters,
EXPLAIN QUERY PLAN, VM bytecode, schema, index inventory, statistics and build versions must
match the frozen evidence in fresh SQLite trials.

This is best among tested SQL alternatives under this workload-specific schema, not a proof of
global optimality. SQLite receives SQL/index tuning while the Kiara schema and API formulations
are held fixed. No claim is made that both engines are equally or exhaustively optimized.
The tuning and evaluation fixtures are the same, not a held-out generalization experiment.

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

| Dataset | Equivalent queries | SQLite / Kiara | Exploratory 95% interval | Lower p50: Kiara / SQLite |
| --- | ---: | ---: | --- | ---: |
| retail-3788 | 5 | 5.650x | 4.579-5.908x | 5 / 0 |
| catalog-10000 | 21 | 2.716x | 2.417-2.935x | 19 / 2 |
| catalog-100000 | 21 | 1.099x | 0.843-1.176x | 13 / 8 |
| schedule-10000 | 21 | 0.923x | 0.790-1.065x | 14 / 7 |
| schedule-100000 | 21 | 0.382x | 0.256-0.443x | 11 / 10 |

Evidence: 50 measured trials, 5 tuning trials, 197 candidates (0 timed out), 1010 timed scenario/trial entries, and 99615 raw execution samples.

KNOWN_DECIMAL_TRUNCATION: 40 scenario/trial entries; excluded from ratios.

UNSUPPORTED: 180 scenario/trial entries; excluded from ratios.

QUERY_TIMEOUT: 0 scenario/trial entries; excluded from ratios.

## Detailed results

Times below are microseconds. The displayed p95 is the median of trial p95s, not a pooled
percentile. With 15 calls, nearest-rank p95 is the maximum and is weak tail-latency evidence.
Use the unrounded raw values when inverting small ratios.

### retail-3788

3,788 genuine stock codes from the attributed UCI Online Retail projection used by the TypeScript report (CC BY 4.0); historical GBP prices, units sold and observed markets. SHA-256 08ee2f3bd9316c8f158c0dc78b00e171ee0302b6c3797d0aa1ea259d2f9d7253

Fixture SHA-256: `04e397cbe48dcf487b9dfbdb8e5e47e587ae6160fa1bd0115af29582525c6234`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **decimal-between-japan**: Japan AND historical unitPrice between GBP 1 and 2 | KNOWN_DECIMAL_TRUNCATION / PASS | 86 / 56 | 16.250 / 87.166 | 18.667 / 99.875 | 101 / 101 | n/a | indexed-default |
| **decimal-lt**: price LESS_THAN [0.20] | KNOWN_DECIMAL_TRUNCATION / PASS | 0 / 121 | 0.125 / 39.500 | 0.125 / 46.625 | 101 / 101 | n/a | indexed-default |
| **keyword-stem**: lanterns | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: candle holdr | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **markets-all**: tags CONTAINS_ALL [Japan, France] | PASS / PASS | 172 / 172 | 19.292 / 148.542 | 29.167 / 173.666 | 101 / 101 | 7.6997x | intersections |
| **markets-either**: tags CONTAINS_EITHER [Japan, Australia] | PASS / PASS | 706 / 706 | 80.250 / 277.917 | 108.875 / 328.209 | 101 / 101 | 3.4631x | intersections |
| **markets-not**: tags NOT_CONTAINS [United Kingdom] | PASS / PASS | 6 / 6 | 45.625 / 216.833 | 53.500 / 251.709 | 101 / 101 | 4.7525x | set-difference |
| **one-edit-suggestion**: lanern | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: lant | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **projection**: tags CONTAINS_EITHER [Japan] | PASS / PASS | 215 / 215 | 25.125 / 228.208 | 36.458 / 316.500 | 101 / 101 | 9.0829x | indexed-default |
| **units-gte**: quantity GREATER_THAN_EQUAL [20000] | PASS / PASS | 18 / 18 | 1.583 / 7.916 | 2.000 / 9.750 | 101 / 101 | 5.0006x | indexed-default |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `markets-either`: Kiara 0.080250 ms; SQLite 0.277917 ms; SQLite/Kiara 3.463140.
  - Plan: `SEARCH v USING COVERING INDEX text_values (field=? AND text_value=?)`.
  - Plan: `USE TEMP B-TREE FOR DISTINCT`.
- `projection`: Kiara 0.025125 ms; SQLite 0.228208 ms; SQLite/Kiara 9.082905.
  - Plan: `SEARCH v0 USING COVERING INDEX text_values (field=? AND text_value=?)`.
  - Plan: `SEARCH r USING INDEX sqlite_autoindex_records_1 (id=?)`.
  - Plan: `USE TEMP B-TREE FOR DISTINCT`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 5.677x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### catalog-10000

10000 seeded synthetic product records: skewed status, regions, enum tiers, sale flags, nullable suppliers, stars, fractional prices, long view counters, varied tags/sizes and multi-word titles. Java Random seed 20261027; not the TypeScript generator's byte-identical rows.

Fixture SHA-256: `383a988f19108a3700f55a21303fa6fe4b1c88f1945e175c409b8a0134c27a13`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **and-three**: active status AND emea region AND Brand7 | PASS / PASS | 29 / 29 | 65.417 / 17.625 | 97.750 / 20.459 | 101 / 101 | 0.2694x | indexed-default |
| **boolean-sale**: on sale AND category3 | PASS / PASS | 129 / 129 | 29.209 / 44.792 | 42.792 / 54.834 | 101 / 101 | 1.5335x | indexed-default |
| **brand-equal**: brand EQUAL [BRAND7] | PASS / PASS | 189 / 189 | 12.875 / 64.875 | 16.542 / 79.375 | 101 / 101 | 5.0388x | indexed-default |
| **decimal-equal**: price EQUAL [19.99] | KNOWN_DECIMAL_TRUNCATION / PASS | 25 / 0 | 1.625 / 3.208 | 1.875 / 3.375 | 101 / 101 | n/a | indexed-default |
| **decimal-gte**: price GREATER_THAN_EQUAL [495.25] | KNOWN_DECIMAL_TRUNCATION / PASS | 101 / 99 | 7.792 / 32.792 | 9.416 / 41.792 | 101 / 101 | n/a | indexed-default |
| **decimal-lte**: price LESS_THAN_EQUAL [19.50] | KNOWN_DECIMAL_TRUNCATION / PASS | 294 / 282 | 23.667 / 97.334 | 29.208 / 121.125 | 101 / 101 | n/a | indexed-default |
| **enum-tier**: tier PRO AND status active | PASS / PASS | 2263 / 2263 | 316.041 / 774.333 | 527.583 / 879.417 | 101 / 101 | 2.4501x | indexed-default |
| **keyword-discovery**: active emea | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-filtered**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-punctuation**: wireless, lamp! | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-stem**: chargers | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **limit-20**: status EQUAL [active] | PASS / PASS | 20 / 20 | 500.500 / 11.000 | 2414.334 / 12.792 | 101 / 101 | n/a | indexed-default |
| **long-views**: serial GREATER_THAN [3004990000] | PASS / PASS | 23 / 23 | 1.917 / 10.333 | 2.125 / 12.666 | 101 / 101 | 5.3902x | indexed-default |
| **one-edit-suggestion**: keybord | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: wirel | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **projection**: brand EQUAL [Brand7] | PASS / PASS | 189 / 189 | 23.458 / 164.042 | 31.792 / 213.959 | 101 / 101 | 6.9930x | indexed-default |
| **region-in**: region EQUAL [emea, apac] | PASS / PASS | 4009 / 4009 | 326.833 / 1302.625 | 643.625 / 1450.416 | 101 / 101 | 3.9856x | indexed-default |
| **sizes-all**: sizes 9 AND 10 AND category3 | PASS / PASS | 29 / 29 | 24.167 / 169.750 | 27.708 / 200.042 | 101 / 101 | 7.0240x | correlated-exists |
| **sizes-either**: size 13 AND region emea | PASS / PASS | 486 / 486 | 127.666 / 378.708 | 169.500 / 460.834 | 101 / 101 | 2.9664x | intersections |
| **stars-between**: quantity BETWEEN 2 and 3 | PASS / PASS | 4054 / 4054 | 404.875 / 1305.708 | 1546.916 / 1460.125 | 101 / 101 | 3.2250x | indexed-default |
| **stars-gt**: quantity GREATER_THAN [4] | PASS / PASS | 2009 / 2009 | 195.917 / 655.708 | 253.291 / 772.167 | 101 / 101 | 3.3469x | indexed-default |
| **stars-gte**: quantity GREATER_THAN_EQUAL [4] | PASS / PASS | 3935 / 3935 | 395.292 / 1225.625 | 1098.250 / 1349.959 | 101 / 101 | 3.1006x | indexed-default |
| **stars-lt**: quantity LESS_THAN [2] | PASS / PASS | 2011 / 2011 | 182.292 / 671.250 | 233.334 / 744.375 | 101 / 101 | 3.6823x | indexed-default |
| **stars-lte**: quantity LESS_THAN_EQUAL [2] | PASS / PASS | 4042 / 4042 | 395.000 / 1348.709 | 818.875 / 1486.708 | 101 / 101 | 3.4145x | indexed-default |
| **status-not-equal**: status NOT_EQUAL [archived] | PASS / PASS | 8000 / 8000 | 718.542 / 2686.834 | 3107.500 / 2970.417 | 101 / 101 | 3.7393x | indexed-default |
| **supplier-known**: supplier known AND Brand7 | PASS / PASS | 175 / 175 | 45.875 / 64.083 | 59.167 / 80.042 | 101 / 101 | 1.3969x | direct-in |
| **supplier-null**: supplier missing AND region emea | PASS / PASS | 195 / 195 | 43.458 / 67.834 | 54.041 / 83.416 | 101 / 101 | 1.5609x | indexed-default |
| **tags-all**: tags CONTAINS_ALL [wireless, premium] | PASS / PASS | 101 / 101 | 12.000 / 170.541 | 16.208 / 204.000 | 101 / 101 | 14.2118x | intersections |
| **tags-either**: tags CONTAINS_EITHER [gift, premium] | PASS / PASS | 2196 / 2196 | 282.917 / 1020.250 | 621.625 / 1169.292 | 101 / 101 | 3.6062x | direct-in |
| **tags-either-null**: Brand7 AND tags missing or contain eco | PASS / PASS | 43 / 43 | 12.041 / 120.375 | 13.750 / 137.250 | 101 / 101 | 9.9971x | correlated-exists |
| **tags-exclude**: active status AND tags exclude clearance | PASS / PASS | 6142 / 6142 | 49350.375 / 2285.208 | 51282.667 / 2562.792 | 58-63 / 101 | 0.0463x | set-difference |
| **typed-results**: brand EQUAL [Brand7] | PASS / PASS | 189 / 189 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `tags-exclude`: Kiara 49.350375 ms; SQLite 2.285208 ms; SQLite/Kiara 0.046306.
  - Plan: `MERGE (EXCEPT)`.
  - Plan: `LEFT`.
  - Plan: `SEARCH r USING COVERING INDEX scalar_status (f_status=?)`.
  - Plan: `RIGHT`.
  - Plan: `SEARCH v USING COVERING INDEX text_values (field=? AND text_value=?)`.
- `tags-all`: Kiara 0.012000 ms; SQLite 0.170541 ms; SQLite/Kiara 14.211750.
  - Plan: `MERGE (INTERSECT)`.
  - Plan: `LEFT`.
  - Plan: `SEARCH v USING COVERING INDEX text_values (field=? AND text_value=?)`.
  - Plan: `RIGHT`.
  - Plan: `SEARCH v USING COVERING INDEX text_values (field=? AND text_value=?)`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 3.085x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### catalog-100000

100000 seeded synthetic product records: skewed status, regions, enum tiers, sale flags, nullable suppliers, stars, fractional prices, long view counters, varied tags/sizes and multi-word titles. Java Random seed 20261027; not the TypeScript generator's byte-identical rows.

Fixture SHA-256: `cb4a74653fef3a19dabbff894b67aeb6986e7ad9b271489c68563e3ff6e8c5d4`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **and-three**: active status AND emea region AND Brand7 | PASS / PASS | 267 / 267 | 1843.042 / 90.250 | 3218.333 / 113.709 | 101 / 101 | 0.0490x | indexed-default |
| **boolean-sale**: on sale AND category3 | PASS / PASS | 1327 / 1327 | 553.709 / 441.000 | 603.917 / 505.875 | 101 / 101 | 0.7964x | indexed-default |
| **brand-equal**: brand EQUAL [BRAND7] | PASS / PASS | 1951 / 1951 | 183.250 / 642.917 | 201.542 / 745.709 | 101 / 101 | 3.5084x | indexed-default |
| **decimal-equal**: price EQUAL [19.99] | KNOWN_DECIMAL_TRUNCATION / PASS | 209 / 3 | 15.792 / 3.583 | 16.875 / 4.459 | 101 / 101 | n/a | indexed-default |
| **decimal-gte**: price GREATER_THAN_EQUAL [495.25] | KNOWN_DECIMAL_TRUNCATION / PASS | 991 / 950 | 84.333 / 295.750 | 93.291 / 352.000 | 101 / 101 | n/a | indexed-default |
| **decimal-lte**: price LESS_THAN_EQUAL [19.50] | KNOWN_DECIMAL_TRUNCATION / PASS | 2975 / 2869 | 364.417 / 901.625 | 380.291 / 1043.834 | 101 / 101 | n/a | indexed-default |
| **enum-tier**: tier PRO AND status active | PASS / PASS | 23329 / 23329 | 8871.166 / 7490.584 | 10649.916 / 7999.750 | 101 / 101 | 0.8444x | indexed-default |
| **keyword-discovery**: active emea | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-filtered**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-punctuation**: wireless, lamp! | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-stem**: chargers | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **limit-20**: status EQUAL [active] | PASS / PASS | 20 / 20 | 13815.000 / 10.834 | 16902.542 / 12.625 | 101 / 101 | n/a | indexed-default |
| **long-views**: serial GREATER_THAN [3004990000] | PASS / PASS | 208 / 208 | 19.916 / 64.958 | 21.917 / 80.584 | 101 / 101 | 3.2616x | indexed-default |
| **one-edit-suggestion**: keybord | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: wirel | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |
| **projection**: brand EQUAL [Brand7] | PASS / PASS | 1951 / 1951 | 304.041 / 2357.584 | 328.417 / 3030.625 | 101 / 101 | 7.7542x | indexed-default |
| **region-in**: region EQUAL [emea, apac] | PASS / PASS | 40009 / 40009 | 8844.375 / 12623.875 | 10220.625 / 13244.625 | 101 / 101 | 1.4273x | direct-in |
| **sizes-all**: sizes 9 AND 10 AND category3 | PASS / PASS | 260 / 260 | 568.875 / 1776.375 | 623.750 / 1891.209 | 101 / 101 | 3.1226x | correlated-exists |
| **sizes-either**: size 13 AND region emea | PASS / PASS | 4866 / 4866 | 3229.792 / 3848.292 | 4109.250 / 4048.208 | 101 / 101 | 1.1915x | intersections |
| **stars-between**: quantity BETWEEN 2 and 3 | PASS / PASS | 39960 / 39960 | 11502.041 / 12474.541 | 13724.792 / 13130.584 | 101 / 101 | 1.0846x | indexed-default |
| **stars-gt**: quantity GREATER_THAN [4] | PASS / PASS | 20122 / 20122 | 4308.875 / 6050.292 | 4899.375 / 6447.708 | 101 / 101 | 1.4041x | indexed-default |
| **stars-gte**: quantity GREATER_THAN_EQUAL [4] | PASS / PASS | 39805 / 39805 | 12335.208 / 11999.625 | 13972.916 / 12507.291 | 101 / 101 | 0.9728x | indexed-default |
| **stars-lt**: quantity LESS_THAN [2] | PASS / PASS | 20235 / 20235 | 4783.375 / 6263.708 | 6499.125 / 6891.125 | 101 / 101 | 1.3095x | indexed-default |
| **stars-lte**: quantity LESS_THAN_EQUAL [2] | PASS / PASS | 40131 / 40131 | 13380.459 / 12529.125 | 18178.917 / 13330.042 | 101 / 101 | 0.9364x | indexed-default |
| **status-not-equal**: status NOT_EQUAL [archived] | PASS / PASS | 80000 / 80000 | 19203.084 / 24792.708 | 25774.750 / 25832.625 | 101 / 101 | 1.2911x | direct-in |
| **supplier-known**: supplier known AND Brand7 | PASS / PASS | 1774 / 1774 | 1446.125 / 597.042 | 2534.917 / 681.833 | 101 / 101 | 0.4129x | direct-in |
| **supplier-null**: supplier missing AND region emea | PASS / PASS | 1980 / 1980 | 906.292 / 644.834 | 1000.625 / 753.708 | 101 / 101 | 0.7115x | indexed-default |
| **tags-all**: tags CONTAINS_ALL [wireless, premium] | PASS / PASS | 1048 / 1048 | 247.625 / 1775.667 | 263.125 / 1928.167 | 101 / 101 | 7.1708x | intersections |
| **tags-either**: tags CONTAINS_EITHER [gift, premium] | PASS / PASS | 21951 / 21951 | 8689.791 / 10951.375 | 10028.333 / 11475.375 | 101 / 101 | 1.2603x | direct-in |
| **tags-either-null**: Brand7 AND tags missing or contain eco | PASS / PASS | 391 / 391 | 219.917 / 1265.166 | 257.333 / 1389.709 | 101 / 101 | 5.7529x | correlated-exists |
| **tags-exclude**: active status AND tags exclude clearance | PASS / PASS | 61996 / 61996 | 1713972.875 / 22410.708 | 1719709.834 / 23207.166 | 15 / 101 | 0.0131x | set-difference |
| **typed-results**: brand EQUAL [Brand7] | PASS / PASS | 1951 / 1951 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `tags-exclude`: Kiara 1713.972875 ms; SQLite 22.410708 ms; SQLite/Kiara 0.013075.
  - Plan: `MERGE (EXCEPT)`.
  - Plan: `LEFT`.
  - Plan: `SEARCH r USING COVERING INDEX scalar_status (f_status=?)`.
  - Plan: `RIGHT`.
  - Plan: `SEARCH v USING COVERING INDEX text_values (field=? AND text_value=?)`.
- `projection`: Kiara 0.304041 ms; SQLite 2.357584 ms; SQLite/Kiara 7.754165.
  - Plan: `SEARCH r USING INDEX composite_7 (f_brand=?)`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 1.252x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### schedule-10000

10000 seeded synthetic events: five event types, 12 cities, 40 venues, varied timestamps and date lists, capacities, age-band prefixes, duration lists, 20% missing seasons, closures and split booking intervals. Java Random seed 20261028.

Fixture SHA-256: `6e5b27872478957ea3152380c0eb705acb26179e3702441d3986a3e6d346575c`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **combined-four-fields**: concert AND city3 AND season July 15 AND capacity 250 | PASS / PASS | 18 / 18 | 1239.791 / 35.542 | 1333.041 / 44.583 | 101 / 101 | 0.0287x | indexed-default |
| **date-between**: city3 AND dates in March | PASS / PASS | 70 / 70 | 300.333 / 27.375 | 326.959 / 33.291 | 101 / 101 | 0.0911x | indexed-default |
| **date-equal**: date EQUAL [2026-03-15] | PASS / PASS | 33 / 33 | 2.917 / 13.250 | 3.334 / 14.833 | 101 / 101 | 4.5423x | indexed-default |
| **date-gt**: date GREATER_THAN [2026-12-29] | PASS / PASS | 46 / 46 | 3.708 / 16.000 | 4.625 / 19.500 | 101 / 101 | 4.3150x | indexed-default |
| **date-range**: season includes July 15 AND tour | PASS / PASS | 374 / 374 | 13314.958 / 136.625 | 13876.250 / 157.791 | 101 / 101 | 0.0103x | indexed-default |
| **date-range-list**: windows CONTAINS_EITHER [2026-12-25] | PASS / PASS | 93 / 93 | 13.958 / 51.625 | 16.625 / 64.708 | 101 / 101 | 3.6986x | intersections |
| **date-range-null**: window EQUAL [null] | PASS / PASS | 2000 / 2000 | 288.875 / 588.041 | 319.834 / 672.917 | 101 / 101 | 2.0356x | indexed-default |
| **dates-all**: dates CONTAINS_ALL [2026-04-11, 2026-07-20] | PASS / PASS | 17 / 17 | 4.125 / 72.500 | 5.084 / 79.667 | 101 / 101 | 17.5758x | intersections |
| **dates-either**: open date pool[10] AND concert | PASS / PASS | 110 / 110 | 26.125 / 148.083 | 29.459 / 167.833 | 101 / 101 | 5.6682x | intersections |
| **datetime-range**: timeWindow CONTAINS_EITHER [2026-04-01 09:30:00] | PASS / PASS | 871 / 871 | 123.167 / 337.708 | 136.459 / 397.833 | 101 / 101 | 2.7419x | indexed-default |
| **datetime-range-list-all**: timeWindows CONTAINS_ALL [2026-04-01 10:00:00, 2026-04-01 14:00:00] | PASS / PASS | 871 / 871 | 127.000 / 825.167 | 145.584 / 874.667 | 101 / 101 | 6.4974x | intersections |
| **limit-20**: category EQUAL [concert] | PASS / PASS | 20 / 20 | 91.792 / 9.708 | 103.875 / 12.625 | 101 / 101 | n/a | indexed-default |
| **prefix-range**: age band includes AA21 AND city3 | PASS / PASS | 280 / 280 | 5388.542 / 92.791 | 5957.542 / 114.750 | 101 / 101 | 0.0172x | indexed-default |
| **range-all**: band CONTAINS_ALL [100, 900] | PASS / PASS | 445 / 445 | 1178.500 / 240.000 | 1272.792 / 294.334 | 101 / 101 | 0.2036x | indexed-default |
| **range-equal**: band EQUAL [100-200] | PASS / PASS | 48 / 48 | 4.917 / 17.708 | 5.958 / 22.375 | 101 / 101 | 3.6014x | indexed-default |
| **range-list-all**: bands CONTAINS_ALL [20, 170] | PASS / PASS | 1232 / 1232 | 252.167 / 2984.792 | 266.000 / 3098.375 | 101 / 101 | 11.8366x | intersections |
| **range-list-point**: duration includes 125 AND city3 | PASS / PASS | 284 / 284 | 210.708 / 481.500 | 269.500 / 553.791 | 101 / 101 | 2.2852x | indexed-default |
| **range-not**: bands NOT_CONTAINS [125] | PASS / PASS | 6793 / 6793 | 2355.417 / 2645.583 | 4788.875 / 2794.750 | 101 / 101 | 1.1232x | set-difference |
| **range-point**: capacity includes 250 AND expo | PASS / PASS | 948 / 948 | 2957.041 / 293.875 | 3183.583 / 320.625 | 101 / 101 | 0.0994x | indexed-default |
| **timestamp-window**: start time June 1, 08:00 inclusive to 12:00 exclusive | PASS / PASS | 7 / 7 | 357.042 / 5.333 | 443.875 / 6.083 | 101 / 101 | 0.0149x | indexed-default |
| **timestamps-all**: timestamps CONTAINS_ALL [2026-02-20 10:00:00, 2026-04-11 10:00:00] | PASS / PASS | 23 / 23 | 7.042 / 72.250 | 7.959 / 81.375 | 101 / 101 | 10.2599x | intersections |
| **timestamps-either**: session pool[5] AND city3 | PASS / PASS | 53 / 53 | 19.542 / 88.292 | 22.708 / 103.208 | 101 / 101 | 4.5181x | intersections |
| **typed-results**: region EQUAL [venue3] | PASS / PASS | 239 / 239 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `date-range`: Kiara 13.314958 ms; SQLite 0.136625 ms; SQLite/Kiara 0.010261.
  - Plan: `SEARCH r USING COVERING INDEX composite_10 (f_category=? AND f_window_prefix=? AND f_window_lower<?)`.
- `dates-all`: Kiara 0.004125 ms; SQLite 0.072500 ms; SQLite/Kiara 17.575758.
  - Plan: `MERGE (INTERSECT)`.
  - Plan: `LEFT`.
  - Plan: `SEARCH v USING COVERING INDEX numeric_values (field=? AND number_value=?)`.
  - Plan: `RIGHT`.
  - Plan: `SEARCH v USING COVERING INDEX numeric_values (field=? AND number_value=?)`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 1.001x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

### schedule-100000

100000 seeded synthetic events: five event types, 12 cities, 40 venues, varied timestamps and date lists, capacities, age-band prefixes, duration lists, 20% missing seasons, closures and split booking intervals. Java Random seed 20261028.

Fixture SHA-256: `c5665efceaaa727ba5404e8fa9482139c56ea1712b6aa59ce3bb4bcd30bf8d03`.

| Query | Status K / S | Matches K / S | p50 us K / S | p95 us K / S | Samples K / S | S/K | Frozen SQLite variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **combined-four-fields**: concert AND city3 AND season July 15 AND capacity 250 | PASS / PASS | 173 / 173 | 57461.958 / 139.000 | 61591.125 / 159.542 | 41-53 / 101 | 0.0024x | indexed-default |
| **date-between**: city3 AND dates in March | PASS / PASS | 735 / 735 | 6566.000 / 230.750 | 7984.167 / 261.458 | 101 / 101 | 0.0351x | indexed-default |
| **date-equal**: date EQUAL [2026-03-15] | PASS / PASS | 279 / 279 | 25.583 / 90.750 | 29.833 / 106.417 | 101 / 101 | 3.5473x | indexed-default |
| **date-gt**: date GREATER_THAN [2026-12-29] | PASS / PASS | 525 / 525 | 51.709 / 160.500 | 58.167 / 185.209 | 101 / 101 | 3.1039x | indexed-default |
| **date-range**: season includes July 15 AND tour | PASS / PASS | 4064 / 4064 | 1074819.167 / 1458.250 | 1111035.000 / 1712.375 | 15 / 101 | 0.0014x | indexed-default |
| **date-range-list**: windows CONTAINS_EITHER [2026-12-25] | PASS / PASS | 1022 / 1022 | 178.166 / 497.084 | 193.958 / 612.166 | 101 / 101 | 2.7900x | direct-in |
| **date-range-null**: window EQUAL [null] | PASS / PASS | 20000 / 20000 | 8727.875 / 5531.208 | 14130.458 / 6301.792 | 101 / 101 | 0.6337x | indexed-default |
| **dates-all**: dates CONTAINS_ALL [2026-04-11, 2026-07-20] | PASS / PASS | 187 / 187 | 72.875 / 666.292 | 79.625 / 727.333 | 101 / 101 | 9.1429x | intersections |
| **dates-either**: open date pool[10] AND concert | PASS / PASS | 1083 / 1083 | 552.042 / 1331.917 | 804.500 / 1427.083 | 101 / 101 | 2.4127x | intersections |
| **datetime-range**: timeWindow CONTAINS_EITHER [2026-04-01 09:30:00] | PASS / PASS | 8262 / 8262 | 2674.666 / 3136.667 | 3420.291 / 3423.250 | 101 / 101 | 1.1727x | indexed-default |
| **datetime-range-list-all**: timeWindows CONTAINS_ALL [2026-04-01 10:00:00, 2026-04-01 14:00:00] | PASS / PASS | 8262 / 8262 | 3160.792 / 8438.084 | 3451.500 / 8906.833 | 101 / 101 | 2.6696x | intersections |
| **limit-20**: category EQUAL [concert] | PASS / PASS | 20 / 20 | 1641.500 / 10.250 | 4417.583 / 16.292 | 101 / 101 | n/a | indexed-default |
| **prefix-range**: age band includes AA21 AND city3 | PASS / PASS | 2836 / 2836 | 164348.542 / 891.792 | 171432.125 / 1034.208 | 16-19 / 101 | 0.0054x | indexed-default |
| **range-all**: band CONTAINS_ALL [100, 900] | PASS / PASS | 4481 / 4481 | 19142.959 / 2119.666 | 21762.167 / 2274.375 | 91-101 / 101 | 0.1107x | indexed-default |
| **range-equal**: band EQUAL [100-200] | PASS / PASS | 495 / 495 | 57.750 / 148.875 | 68.000 / 171.625 | 101 / 101 | 2.5779x | indexed-default |
| **range-list-all**: bands CONTAINS_ALL [20, 170] | PASS / PASS | 12594 / 12594 | 7270.584 / 39512.541 | 9105.750 / 43568.167 | 101 / 64-78 | 5.4346x | intersections |
| **range-list-point**: duration includes 125 AND city3 | PASS / PASS | 2547 / 2547 | 6223.375 / 5491.375 | 7681.834 / 7165.209 | 101 / 101 | 0.8824x | indexed-default |
| **range-not**: bands NOT_CONTAINS [125] | PASS / PASS | 68803 / 68803 | 51045.958 / 27223.625 | 55664.875 / 30320.709 | 35-60 / 94-101 | 0.5333x | set-difference |
| **range-point**: capacity includes 250 AND expo | PASS / PASS | 9294 / 9294 | 54264.375 / 2738.542 | 59277.583 / 2924.667 | 42-58 / 101 | 0.0505x | indexed-default |
| **timestamp-window**: start time June 1, 08:00 inclusive to 12:00 exclusive | PASS / PASS | 77 / 77 | 8211.792 / 27.167 | 11257.875 / 38.959 | 101 / 101 | 0.0033x | indexed-default |
| **timestamps-all**: timestamps CONTAINS_ALL [2026-02-20 10:00:00, 2026-04-11 10:00:00] | PASS / PASS | 214 / 214 | 85.666 / 674.833 | 96.750 / 742.042 | 101 / 101 | 7.8775x | intersections |
| **timestamps-either**: session pool[5] AND city3 | PASS / PASS | 461 / 461 | 360.667 / 744.416 | 425.750 / 805.334 | 101 / 101 | 2.0640x | intersections |
| **typed-results**: region EQUAL [venue3] | PASS / PASS | 2577 / 2577 | n/a / n/a | n/a / n/a | 0 / 0 | n/a | not timed |

Lowest and highest per-query ratios (descriptive, not universal speedups):

- `date-range`: Kiara 1074.819167 ms; SQLite 1.458250 ms; SQLite/Kiara 0.001357.
  - Plan: `SEARCH r USING COVERING INDEX composite_10 (f_category=? AND f_window_prefix=? AND f_window_lower<?)`.
- `dates-all`: Kiara 0.072875 ms; SQLite 0.666292 ms; SQLite/Kiara 9.142943.
  - Plan: `MERGE (INTERSECT)`.
  - Plan: `LEFT`.
  - Plan: `SEARCH v USING COVERING INDEX numeric_values (field=? AND number_value=?)`.
  - Plan: `RIGHT`.
  - Plan: `SEARCH v USING COVERING INDEX numeric_values (field=? AND number_value=?)`.

Post hoc sensitivity: removing the minimum and maximum ratios yields 0.435x. **Do not discard those queries or replace the primary aggregate with this value.** This changes workload composition, unlike the fixed-workload bootstrap.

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

## Tuning disclosure: what was done and what it cost

This is a tuned SQLite experiment, not an out-of-the-box configuration.
The measured databases each contained **38 indexes**:

| Index category | Count |
| --- | ---: |
| Generic scalar indexes, with IDs for covering scans | 17 |
| Scalar interval-bound indexes | 4 |
| List owner/value/interval indexes | 5 |
| Workload-specific compound indexes | 11 |
| Automatic primary-key index | 1 |
| **Total** | **38** |

We explicitly created 37 indexes; SQLite created one for the primary key.
This is the inventory we created, **not proof that all 38 were required** or
used by every dataset/query. Identifying a minimal useful subset needs an
index-removal experiment with plan/performance verification.

Compound indexes were designed for brand/status/region, active/category,
tier/status, optional/region, brand/optional, category/brand, brand/date,
brand/prefixed interval, category/brand/capacity/season, category/capacity,
and category/season. List interval indexes included both lower-first and
upper-first endpoint order. Full ANALYZE supplied planner statistics.
Prepared statements avoided timed SQL compilation and binding.
Temporary work was kept in memory, with a 256-MiB suggested page-cache target.

Across the five datasets, 197 SQL candidates were validated and timed.
Alternatives included indexed joins, direct list/IN queries, EXISTS/NOT EXISTS,
EXCEPT and INTERSECT. Each received warmup and 21 samples; its lowest-median
candidate was frozen before fresh measurement. No candidate timed out in the
completed tuned experiment. Native plans, VM bytecode and index inventories
were retained and checked, rather than assuming index creation implied use.

Kiara used its existing schema/internal indexes and query formulations without
manually designed query-specific compound indexes. It was not unindexed, and
its alternative query formulations were not exhaustively optimized.
SQLite therefore received additional workload-specific physical-design effort.

Additional indexes entail construction, storage and write-maintenance costs.
These were outside the read timer; this experiment does not quantify their
total cost or establish memory, write, build-time or overall database superiority.
A separate [generic-index baseline](sqlite-untuned-comparison.md) omits the
11 workload-specific compound indexes, extra upper-first list interval index,
SQL candidate selection and explicit ANALYZE. It retains generic indexing and
SQLite's normal planner, so it is not an index-free or deliberately scan-only test.
