# Kiara DB and VoltDB CE: instrumented query-execution comparison

**Scope:** Kiara 2.0.16 versus AGPL VoltDB Community Edition 10.1.1 (2020).
This is not a comparison with current commercial VoltDB. It measures synchronous,
warm, single-partition read execution, not client-visible latency or transaction throughput.

[Raw trials, tuning alternatives, procedure sources, plans and index catalogs](../benchmarks/voltdb-query-execution.json) |
[Reproduction](../benchmarks/voltdb/README.md) |
[Execution harness](../benchmarks/src/main/java/com/kapoorlabs/benchmark/VoltExecutionBenchmark.java)

Generated: 2026-12-14T04:08:14.786818Z.

## Timing boundary

| Included / excluded | Kiara DB | VoltDB CE |
| --- | --- | --- |
| Measured region | `StoreSearch.query` | Server-side `voltQueueSQL` through `voltExecuteSQL(true)` |
| Query preparation | Conditions and projection prepared before timer | SQL precompiled at procedure creation; arguments prepared before timer |
| Included | Query evaluation and eager result-map creation | SQL execution and native/Java VoltTable result creation, including the Java/native handoff |
| Excluded | Adapter ID extraction and correctness checks | Dispatch/queue wait before the procedure, client/server transport, client decoding and correctness checks |
| Clock | `System.nanoTime` in worker JVM | `System.nanoTime` inside the server procedure |

Result creation is deliberately included, but its representation differs (Java maps versus VoltTables).
This is **not pure index traversal, CPU time, or equal-output-encoding cost**. Transaction work outside
the timed procedure region is not measured. No estimated network latency is subtracted.
Both clocks record an additional back-to-back timer pair outside the measured query; its raw cost is
retained, not subtracted. Returning the timing table also happens outside the measured region.
The timing procedure is benchmark-only instrumentation: its clock result is nondeterministic,
uses read-only SQL, and is run with k-safety zero. It is not a production/replicated procedure design.

## VoltDB setup and tuning

- Precompiled Java SQL procedures replace timed ad-hoc SQL. Procedures route to one partition using a
  separate partitioned routing table; benchmark data is replicated and locally readable at that site.
  This intentionally favorable configuration keeps the entire fixture local to one execution site.
  It does not demonstrate a scalable partitioning strategy for these global queries.
- Baseline primary-key, scalar, text-list, numeric-list and interval indexes remain present.
  Additional compound indexes cover brand/status/region, sale/category, tier/status, missing/region,
  brand/missing, category/brand, brand/date, brand/prefixed interval, and the combined
  category/brand/capacity/season query; an upper-endpoint-first list interval index is also tested
  alongside the lower-endpoint-first index.
- SQL alternatives include the existing indexed join, direct list queries that remove redundant record
  joins, scalar/list equality `IN` predicates, simplified scalar exclusions under the non-null
  sentinel representation, set difference for list exclusions, and explicit
  record-first/value-first join orders where applicable.
  All eligible alternatives must pass the independent result oracle, including paired interval endpoints.
- Each alternative receives separate warmup and 21 server-side timing samples during tuning.
  The lowest median candidate is frozen per dataset/scenario. Final trials do not choose the
  fastest individual sample or reselect the SQL. A tuning-only query timeout is recorded as a failed
  candidate with no usable timings; it cannot win selection. Other errors or incorrect results abort
  tuning, and any error during final measurement aborts that trial.
  Final execution plans must equal the frozen plan
  after removing generated object-name identifiers.
- Tuning uses the same fixture/query definitions as evaluation and therefore is workload-specific,
  not a held-out generalization experiment. Only the documented candidates were evaluated:
  **best among tested candidates is not a provably optimal VoltDB configuration**.
  Index inventories, native plans, procedure source and all candidate samples are in the raw data.
  A scan is not automatically a missing-index defect: broad predicates can be faster with a
  sequential scan than repeated index lookups. The tuning compares those predicate rewrites too.

## Experimental protocol

Both execution environments are Linux containers on the same Docker host, each limited to four CPUs
and 8 GiB, with a 4-GiB Java heap. Kiara uses JDK 21; this legacy VoltDB server uses JDK 11.
This runtime difference remains a confounder. Host scheduling, VM behavior and unrelated host load
are not controlled as on dedicated bare-metal hardware. Container images and runtime details are
recorded in the raw platform evidence.

Each measured trial starts a fresh worker; VoltDB is also restarted before each of its measured
trials. Engine order alternates by trial. Each trial rebuilds identical seeded data and indexes
outside query timing. Scenario order is shuffled reproducibly. Warmup is at least ten calls and
1,000 ms by default. Sampling is bounded at 101 calls / 3,000 ms with at least 15 calls; the budget
controls wall-clock acquisition, not the stored execution duration. Slow queries can exceed the budget.
Inputs, index preparation, procedure compilation, plan inspection, transport and validation are untimed.
All results are actually produced and consumed; there is no count-only shortcut or result cache.
OS page caches may remain warm even when JVMs restart.

Five fixture entries cover retail (3,788 rows), catalogs (10,000/100,000), and schedules
(10,000/100,000). Integer fields, date/time values, nulls, any/all/exclusion and interval predicates
use the same independent scan oracle. Fractional-price discrepancies are disclosed and excluded.
Java-object reconstruction is correctness-checked but not timed. Text search/suggestion modes have
no equivalent adapter and are explicitly untimed. Limited subsets are validated but excluded from
equivalent-result ratios. ID and projection queries are measured separately by their declared shapes.

## Summary

Ratios are **VoltDB execution time / Kiara execution time**: above 1 favors Kiara, below 1 favors VoltDB.
Per-query p50 is the median of trial p50s; the dataset ratio is the unweighted geometric mean of
equivalent-query ratios. Workload frequency is not modeled. Five trials are the default, not a claim
that every query or production workload behaves alike.

The 95% interval is an exploratory percentile bootstrap (5,000 resamples, fixed seed), resampling
whole trials independently per engine and preserving cross-query correlation within each trial.
It describes trial variability for these fixed queries, not uncertainty over other datasets, hardware,
software versions or tuning candidates. Few trials limit its reliability; it is not proof of superiority.

| Dataset | Trials per engine | Equivalent queries | V/K aggregate ratio | Exploratory 95% interval | Lower median K / V |
| --- | ---: | ---: | ---: | --- | --- |
| retail-3788 | 5 | 5 | 191.413x | 173.570-291.032x | 5 / 0 |
| catalog-10000 | 5 | 21 | 20.280x | 18.376-22.284x | 20 / 1 |
| catalog-100000 | 5 | 21 | 7.991x | 3.822-8.559x | 19 / 2 |
| schedule-10000 | 5 | 21 | 22.563x | 20.977-24.217x | 17 / 4 |
| schedule-100000 | 5 | 21 | 11.052x | 10.619-11.271x | 16 / 5 |

### Tuning failures

The following candidates exceeded the server's 10-second query limit. They were excluded from selection, not treated as timed samples.

| Dataset | Query | Candidate | Outcome |
| --- | --- | --- | --- |
| schedule-100000 | range-list-point | record-first | Query timeout |

## Per-query results

Times are microseconds. p50 and p95 are medians of per-trial nearest-rank percentiles,
not pooled percentiles. Ranges show the minimum/maximum samples across trials.
p95 from short samples is descriptive and should not be treated as a production tail-latency estimate.
`n/a` is not zero; ratios are withheld for unsupported, untimed, fractional-mismatch and limited queries.

### retail-3788

Fixture SHA-256: `04e397cbe48dcf487b9dfbdb8e5e47e587ae6160fa1bd0115af29582525c6234`.

| Query | Status K / V | Matches K / V | p50 us K / V | p95 us K / V | Samples K / V | V/K | Frozen VoltDB variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **decimal-between-japan**: Japan AND historical unitPrice between GBP 1 and 2 | KNOWN_DECIMAL_TRUNCATION / PASS | 86 / 56 | 14.458 / 2833.750 | 15.666 / 3110.042 | 101 / 101 | n/a | value-first |
| **decimal-lt**: price LESS_THAN [0.20] | KNOWN_DECIMAL_TRUNCATION / PASS | 0 / 121 | 0.125 / 181.292 | 0.167 / 255.500 | 101 / 101 | n/a | indexed-default |
| **keyword-stem**: lanterns | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: candle holdr | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **markets-all**: tags CONTAINS_ALL [Japan, France] | PASS / PASS | 172 / 172 | 17.250 / 14336.333 | 19.709 / 14985.334 | 101 / 101 | 831.092x | direct-in |
| **markets-either**: tags CONTAINS_EITHER [Japan, Australia] | PASS / PASS | 706 / 706 | 69.333 / 4976.291 | 82.541 / 5341.917 | 101 / 101 | 71.774x | direct-in |
| **markets-not**: tags NOT_CONTAINS [United Kingdom] | PASS / PASS | 6 / 6 | 40.041 / 37442.834 | 44.500 / 38540.000 | 101 / 76-84 | 935.112x | set-difference |
| **one-edit-suggestion**: lanern | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: lant | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **projection**: tags CONTAINS_EITHER [Japan] | PASS / PASS | 215 / 215 | 23.500 / 3943.166 | 34.500 / 4166.750 | 101 / 101 | 167.794x | value-first |
| **units-gte**: quantity GREATER_THAN_EQUAL [20000] | PASS / PASS | 18 / 18 | 1.542 / 42.334 | 1.959 / 89.833 | 101 / 101 | 27.454x | indexed-default |

Diagnostic median timer-pair cost: Kiara 0 ns; VoltDB 417 ns (not subtracted).

### catalog-10000

Fixture SHA-256: `383a988f19108a3700f55a21303fa6fe4b1c88f1945e175c409b8a0134c27a13`.

| Query | Status K / V | Matches K / V | p50 us K / V | p95 us K / V | Samples K / V | V/K | Frozen VoltDB variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **and-three**: active status AND emea region AND Brand7 | PASS / PASS | 29 / 29 | 65.708 / 93.084 | 75.583 / 168.542 | 101 / 101 | 1.417x | indexed-default |
| **boolean-sale**: on sale AND category3 | PASS / PASS | 129 / 129 | 28.875 / 240.875 | 34.167 / 291.542 | 101 / 101 | 8.342x | indexed-default |
| **brand-equal**: brand EQUAL [BRAND7] | PASS / PASS | 189 / 189 | 14.250 / 244.875 | 16.333 / 285.291 | 101 / 101 | 17.184x | indexed-default |
| **decimal-equal**: price EQUAL [19.99] | KNOWN_DECIMAL_TRUNCATION / PASS | 25 / 0 | 1.917 / 25.375 | 2.291 / 80.667 | 101 / 101 | n/a | indexed-default |
| **decimal-gte**: price GREATER_THAN_EQUAL [495.25] | KNOWN_DECIMAL_TRUNCATION / PASS | 101 / 99 | 8.125 / 101.917 | 9.292 / 159.250 | 101 / 101 | n/a | indexed-default |
| **decimal-lte**: price LESS_THAN_EQUAL [19.50] | KNOWN_DECIMAL_TRUNCATION / PASS | 294 / 282 | 26.208 / 368.917 | 32.792 / 416.875 | 101 / 101 | n/a | indexed-default |
| **enum-tier**: tier PRO AND status active | PASS / PASS | 2263 / 2263 | 333.375 / 4209.375 | 425.833 / 4455.042 | 101 / 101 | 12.627x | indexed-default |
| **keyword-discovery**: active emea | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-filtered**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-punctuation**: wireless, lamp! | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-stem**: chargers | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **limit-20**: status EQUAL [active] | PASS / PASS | 20 / 20 | 554.583 / 63.333 | 784.500 / 116.958 | 101 / 101 | n/a | indexed-default |
| **long-views**: serial GREATER_THAN [3004990000] | PASS / PASS | 23 / 23 | 2.042 / 37.750 | 2.542 / 51.792 | 101 / 101 | 18.487x | indexed-default |
| **one-edit-suggestion**: keybord | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: wirel | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **projection**: brand EQUAL [Brand7] | PASS / PASS | 189 / 189 | 26.208 / 341.125 | 32.042 / 388.542 | 101 / 101 | 13.016x | indexed-default |
| **region-in**: region EQUAL [emea, apac] | PASS / PASS | 4009 / 4009 | 376.625 / 11395.708 | 457.042 / 12033.833 | 101 / 101 | 30.257x | scalar-rewrite |
| **sizes-all**: sizes 9 AND 10 AND category3 | PASS / PASS | 29 / 29 | 24.750 / 18279.167 | 29.000 / 18761.041 | 101 / 101 | 738.552x | indexed-default |
| **sizes-either**: size 13 AND region emea | PASS / PASS | 486 / 486 | 130.833 / 32754.625 | 163.000 / 33308.417 | 101 / 86-91 | 250.354x | indexed-default |
| **stars-between**: quantity BETWEEN 2 and 3 | PASS / PASS | 4054 / 4054 | 521.333 / 5090.583 | 1351.291 / 5351.084 | 101 / 101 | 9.765x | indexed-default |
| **stars-gt**: quantity GREATER_THAN [4] | PASS / PASS | 2009 / 2009 | 203.541 / 1627.916 | 233.750 / 2068.042 | 101 / 101 | 7.998x | indexed-default |
| **stars-gte**: quantity GREATER_THAN_EQUAL [4] | PASS / PASS | 3935 / 3935 | 534.958 / 3679.083 | 865.625 / 3828.708 | 101 / 101 | 6.877x | indexed-default |
| **stars-lt**: quantity LESS_THAN [2] | PASS / PASS | 2011 / 2011 | 202.666 / 3001.084 | 226.416 / 3516.000 | 101 / 101 | 14.808x | indexed-default |
| **stars-lte**: quantity LESS_THAN_EQUAL [2] | PASS / PASS | 4042 / 4042 | 541.375 / 6273.666 | 819.417 / 6551.792 | 101 / 101 | 11.588x | indexed-default |
| **status-not-equal**: status NOT_EQUAL [archived] | PASS / PASS | 8000 / 8000 | 2647.042 / 11554.959 | 3182.833 / 11803.084 | 101 / 101 | 4.365x | scalar-rewrite |
| **supplier-known**: supplier known AND Brand7 | PASS / PASS | 175 / 175 | 47.542 / 353.125 | 57.458 / 470.625 | 101 / 101 | 7.428x | scalar-rewrite |
| **supplier-null**: supplier missing AND region emea | PASS / PASS | 195 / 195 | 44.541 / 354.417 | 52.708 / 456.375 | 101 / 101 | 7.957x | indexed-default |
| **tags-all**: tags CONTAINS_ALL [wireless, premium] | PASS / PASS | 101 / 101 | 13.333 / 20292.416 | 16.000 / 20896.583 | 101 / 101 | 1521.969x | direct-in |
| **tags-either**: tags CONTAINS_EITHER [gift, premium] | PASS / PASS | 2196 / 2196 | 334.125 / 15483.875 | 412.916 / 16220.000 | 101 / 101 | 46.342x | direct-in |
| **tags-either-null**: Brand7 AND tags missing or contain eco | PASS / PASS | 43 / 43 | 12.708 / 6356.708 | 14.250 / 6810.375 | 101 / 101 | 500.213x | record-first |
| **tags-exclude**: active status AND tags exclude clearance | PASS / PASS | 6142 / 6142 | 50226.583 / 48703.500 | 50945.958 / 50824.292 | 57-61 / 58-60 | 0.970x | set-difference |
| **typed-results**: brand EQUAL [Brand7] | PASS / PASS | 189 / 189 | n/a | n/a | 0 / 0 | n/a | not timed |

Diagnostic median timer-pair cost: Kiara 0 ns; VoltDB 334 ns (not subtracted).

### catalog-100000

Fixture SHA-256: `cb4a74653fef3a19dabbff894b67aeb6986e7ad9b271489c68563e3ff6e8c5d4`.

| Query | Status K / V | Matches K / V | p50 us K / V | p95 us K / V | Samples K / V | V/K | Frozen VoltDB variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **and-three**: active status AND emea region AND Brand7 | PASS / PASS | 267 / 267 | 1977.083 / 559.292 | 2312.333 / 575.375 | 101 / 101 | 0.283x | indexed-default |
| **boolean-sale**: on sale AND category3 | PASS / PASS | 1327 / 1327 | 552.292 / 2131.791 | 649.792 / 2402.625 | 101 / 101 | 3.860x | indexed-default |
| **brand-equal**: brand EQUAL [BRAND7] | PASS / PASS | 1951 / 1951 | 198.500 / 2120.875 | 218.542 / 2374.541 | 101 / 101 | 10.685x | indexed-default |
| **decimal-equal**: price EQUAL [19.99] | KNOWN_DECIMAL_TRUNCATION / PASS | 209 / 3 | 18.166 / 31.042 | 19.417 / 42.916 | 101 / 101 | n/a | indexed-default |
| **decimal-gte**: price GREATER_THAN_EQUAL [495.25] | KNOWN_DECIMAL_TRUNCATION / PASS | 991 / 950 | 87.125 / 718.208 | 98.833 / 815.958 | 101 / 101 | n/a | indexed-default |
| **decimal-lte**: price LESS_THAN_EQUAL [19.50] | KNOWN_DECIMAL_TRUNCATION / PASS | 2975 / 2869 | 424.709 / 3396.000 | 457.333 / 3669.500 | 101 / 101 | n/a | indexed-default |
| **enum-tier**: tier PRO AND status active | PASS / PASS | 23329 / 23329 | 10063.875 / 34824.917 | 11393.959 / 38057.041 | 101 / 75-79 | 3.460x | indexed-default |
| **keyword-discovery**: active emea | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-filtered**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-punctuation**: wireless, lamp! | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-stem**: chargers | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **keyword-typo**: wireles lamp | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **limit-20**: status EQUAL [active] | PASS / PASS | 20 / 20 | 14545.042 / 62.833 | 15297.333 / 85.208 | 91-101 / 101 | n/a | indexed-default |
| **long-views**: serial GREATER_THAN [3004990000] | PASS / PASS | 208 / 208 | 21.875 / 176.625 | 24.125 / 189.125 | 101 / 101 | 8.074x | indexed-default |
| **one-edit-suggestion**: keybord | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **prefix-predictions**: wirel | UNSUPPORTED / UNSUPPORTED | n/a / n/a | n/a | n/a | 0 / 0 | n/a | not timed |
| **projection**: brand EQUAL [Brand7] | PASS / PASS | 1951 / 1951 | 340.250 / 3103.083 | 386.875 / 3601.541 | 101 / 101 | 9.120x | indexed-default |
| **region-in**: region EQUAL [emea, apac] | PASS / PASS | 40009 / 40009 | 9280.750 / 93420.042 | 10648.708 / 98557.083 | 101 / 28-31 | 10.066x | scalar-rewrite |
| **sizes-all**: sizes 9 AND 10 AND category3 | PASS / PASS | 260 / 260 | 558.958 / 173440.084 | 728.250 / 184739.958 | 101 / 17-18 | 310.292x | indexed-default |
| **sizes-either**: size 13 AND region emea | PASS / PASS | 4866 / 4866 | 3237.708 / 321711.916 | 5002.000 / 338258.167 | 101 / 15 | 99.364x | value-first |
| **stars-between**: quantity BETWEEN 2 and 3 | PASS / PASS | 39960 / 39960 | 12764.209 / 39720.542 | 13188.584 / 43759.083 | 84-101 / 63-68 | 3.112x | indexed-default |
| **stars-gt**: quantity GREATER_THAN [4] | PASS / PASS | 20122 / 20122 | 4988.917 / 13761.458 | 5531.166 / 15148.292 | 101 / 101 | 2.758x | indexed-default |
| **stars-gte**: quantity GREATER_THAN_EQUAL [4] | PASS / PASS | 39805 / 39805 | 12653.792 / 27322.375 | 13241.750 / 29621.792 | 86-101 / 86-93 | 2.159x | indexed-default |
| **stars-lt**: quantity LESS_THAN [2] | PASS / PASS | 20235 / 20235 | 5028.542 / 25134.500 | 6928.041 / 26342.042 | 101 / 99-101 | 4.998x | indexed-default |
| **stars-lte**: quantity LESS_THAN_EQUAL [2] | PASS / PASS | 40131 / 40131 | 12756.916 / 49705.417 | 14503.625 / 54611.667 | 86-101 / 51-55 | 3.896x | indexed-default |
| **status-not-equal**: status NOT_EQUAL [archived] | PASS / PASS | 80000 / 80000 | 19379.166 / 104728.959 | 21664.542 / 107489.625 | 64-101 / 26-27 | 5.404x | scalar-rewrite |
| **supplier-known**: supplier known AND Brand7 | PASS / PASS | 1774 / 1774 | 1551.667 / 2870.833 | 2213.125 / 3202.459 | 101 / 101 | 1.850x | scalar-rewrite |
| **supplier-null**: supplier missing AND region emea | PASS / PASS | 1980 / 1980 | 1008.958 / 3151.666 | 1654.875 / 3313.084 | 101 / 101 | 3.124x | indexed-default |
| **tags-all**: tags CONTAINS_ALL [wireless, premium] | PASS / PASS | 1048 / 1048 | 258.375 / 181803.376 | 273.709 / 191378.292 | 101 / 16-17 | 703.642x | direct-in |
| **tags-either**: tags CONTAINS_EITHER [gift, premium] | PASS / PASS | 21951 / 21951 | 9083.291 / 135099.292 | 9489.375 / 141459.042 | 101 / 21-22 | 14.873x | direct-in |
| **tags-either-null**: Brand7 AND tags missing or contain eco | PASS / PASS | 391 / 391 | 208.166 / 60739.667 | 257.833 / 63035.417 | 101 / 47-50 | 291.785x | record-first |
| **tags-exclude**: active status AND tags exclude clearance | PASS / PASS | 61996 / 61996 | 1669819.042 / 473610.084 | 1694238.834 / 509778.125 | 15 / 15 | 0.284x | set-difference |
| **typed-results**: brand EQUAL [Brand7] | PASS / PASS | 1951 / 1951 | n/a | n/a | 0 / 0 | n/a | not timed |

Diagnostic median timer-pair cost: Kiara 0 ns; VoltDB 291 ns (not subtracted).

### schedule-10000

Fixture SHA-256: `6e5b27872478957ea3152380c0eb705acb26179e3702441d3986a3e6d346575c`.

| Query | Status K / V | Matches K / V | p50 us K / V | p95 us K / V | Samples K / V | V/K | Frozen VoltDB variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **combined-four-fields**: concert AND city3 AND season July 15 AND capacity 250 | PASS / PASS | 18 / 18 | 1078.166 / 1211.875 | 1107.666 / 1234.334 | 101 / 101 | 1.124x | indexed-default |
| **date-between**: city3 AND dates in March | PASS / PASS | 70 / 70 | 285.750 / 133.750 | 301.584 / 150.000 | 101 / 101 | 0.468x | indexed-default |
| **date-equal**: date EQUAL [2026-03-15] | PASS / PASS | 33 / 33 | 2.875 / 62.500 | 3.375 / 68.458 | 101 / 101 | 21.739x | indexed-default |
| **date-gt**: date GREATER_THAN [2026-12-29] | PASS / PASS | 46 / 46 | 4.083 / 58.584 | 4.750 / 76.416 | 101 / 101 | 14.348x | indexed-default |
| **date-range**: season includes July 15 AND tour | PASS / PASS | 374 / 374 | 11448.042 / 10655.459 | 11979.167 / 11595.500 | 101 / 101 | 0.931x | indexed-default |
| **date-range-list**: windows CONTAINS_EITHER [2026-12-25] | PASS / PASS | 93 / 93 | 14.500 / 563.833 | 15.625 / 608.541 | 101 / 101 | 38.885x | direct-in |
| **date-range-null**: window EQUAL [null] | PASS / PASS | 2000 / 2000 | 305.459 / 2073.208 | 324.542 / 2438.500 | 101 / 101 | 6.787x | indexed-default |
| **dates-all**: dates CONTAINS_ALL [2026-04-11, 2026-07-20] | PASS / PASS | 17 / 17 | 4.834 / 7780.292 | 5.500 / 8413.375 | 101 / 101 | 1609.494x | direct-in |
| **dates-either**: open date pool[10] AND concert | PASS / PASS | 110 / 110 | 26.042 / 6023.542 | 27.625 / 6270.917 | 101 / 101 | 231.301x | value-first |
| **datetime-range**: timeWindow CONTAINS_EITHER [2026-04-01 09:30:00] | PASS / PASS | 871 / 871 | 125.667 / 5560.250 | 137.125 / 6207.500 | 101 / 101 | 44.246x | indexed-default |
| **datetime-range-list-all**: timeWindows CONTAINS_ALL [2026-04-01 10:00:00, 2026-04-01 14:00:00] | PASS / PASS | 871 / 871 | 125.666 / 54027.459 | 139.000 / 56360.625 | 101 / 54-55 | 429.929x | direct-in |
| **limit-20**: category EQUAL [concert] | PASS / PASS | 20 / 20 | 96.750 / 45.541 | 105.458 / 57.209 | 101 / 101 | n/a | indexed-default |
| **prefix-range**: age band includes AA21 AND city3 | PASS / PASS | 280 / 280 | 4918.542 / 4408.708 | 5553.375 / 5054.875 | 101 / 101 | 0.896x | indexed-default |
| **range-all**: band CONTAINS_ALL [100, 900] | PASS / PASS | 445 / 445 | 1128.542 / 18222.291 | 1158.208 / 19860.625 | 101 / 101 | 16.147x | indexed-default |
| **range-equal**: band EQUAL [100-200] | PASS / PASS | 48 / 48 | 5.500 / 78.042 | 6.125 / 86.541 | 101 / 101 | 14.189x | indexed-default |
| **range-list-all**: bands CONTAINS_ALL [20, 170] | PASS / PASS | 1232 / 1232 | 272.250 / 121617.458 | 284.042 / 124261.750 | 101 / 25 | 446.712x | direct-in |
| **range-list-point**: duration includes 125 AND city3 | PASS / PASS | 284 / 284 | 234.375 / 58591.750 | 254.041 / 60817.708 | 101 / 50-51 | 249.991x | indexed-default |
| **range-not**: bands NOT_CONTAINS [125] | PASS / PASS | 6793 / 6793 | 1983.208 / 77870.583 | 2661.292 / 81151.250 | 101 / 36-38 | 39.265x | set-difference |
| **range-point**: capacity includes 250 AND expo | PASS / PASS | 948 / 948 | 2752.542 / 10179.959 | 2884.750 / 11275.625 | 101 / 101 | 3.698x | indexed-default |
| **timestamp-window**: start time June 1, 08:00 inclusive to 12:00 exclusive | PASS / PASS | 7 / 7 | 338.791 / 32.291 | 367.750 / 53.125 | 101 / 101 | 0.095x | indexed-default |
| **timestamps-all**: timestamps CONTAINS_ALL [2026-02-20 10:00:00, 2026-04-11 10:00:00] | PASS / PASS | 23 / 23 | 7.167 / 7644.292 | 7.542 / 8302.292 | 101 / 101 | 1066.596x | direct-in |
| **timestamps-either**: session pool[5] AND city3 | PASS / PASS | 53 / 53 | 20.333 / 5552.292 | 21.250 / 5887.500 | 101 / 101 | 273.068x | indexed-default |
| **typed-results**: region EQUAL [venue3] | PASS / PASS | 239 / 239 | n/a | n/a | 0 / 0 | n/a | not timed |

Diagnostic median timer-pair cost: Kiara 0 ns; VoltDB 292 ns (not subtracted).

### schedule-100000

Fixture SHA-256: `c5665efceaaa727ba5404e8fa9482139c56ea1712b6aa59ce3bb4bcd30bf8d03`.

| Query | Status K / V | Matches K / V | p50 us K / V | p95 us K / V | Samples K / V | V/K | Frozen VoltDB variant |
| --- | --- | ---: | ---: | ---: | --- | ---: | --- |
| **combined-four-fields**: concert AND city3 AND season July 15 AND capacity 250 | PASS / PASS | 173 / 173 | 52564.208 / 11787.166 | 55955.542 / 12784.292 | 56-58 / 101 | 0.224x | indexed-default |
| **date-between**: city3 AND dates in March | PASS / PASS | 735 / 735 | 5398.834 / 1138.083 | 6889.542 / 1349.500 | 101 / 101 | 0.211x | indexed-default |
| **date-equal**: date EQUAL [2026-03-15] | PASS / PASS | 279 / 279 | 25.792 / 317.125 | 26.875 / 333.417 | 101 / 101 | 12.295x | indexed-default |
| **date-gt**: date GREATER_THAN [2026-12-29] | PASS / PASS | 525 / 525 | 51.042 / 396.166 | 55.916 / 418.333 | 101 / 101 | 7.762x | indexed-default |
| **date-range**: season includes July 15 AND tour | PASS / PASS | 4064 / 4064 | 1003307.875 / 116238.667 | 1017541.459 / 120063.250 | 15 / 26 | 0.116x | indexed-default |
| **date-range-list**: windows CONTAINS_EITHER [2026-12-25] | PASS / PASS | 1022 / 1022 | 153.000 / 5536.042 | 163.667 / 6292.916 | 101 / 101 | 36.183x | direct-in |
| **date-range-null**: window EQUAL [null] | PASS / PASS | 20000 / 20000 | 7458.916 / 23104.375 | 7855.000 / 25472.500 | 101 / 101 | 3.098x | indexed-default |
| **dates-all**: dates CONTAINS_ALL [2026-04-11, 2026-07-20] | PASS / PASS | 187 / 187 | 69.625 / 81943.834 | 75.875 / 86602.250 | 101 / 36-37 | 1176.931x | direct-in |
| **dates-either**: open date pool[10] AND concert | PASS / PASS | 1083 / 1083 | 477.166 / 72751.041 | 545.916 / 74968.333 | 101 / 41-42 | 152.465x | value-first |
| **datetime-range**: timeWindow CONTAINS_EITHER [2026-04-01 09:30:00] | PASS / PASS | 8262 / 8262 | 2427.834 / 59220.333 | 2847.375 / 62010.084 | 101 / 49-50 | 24.392x | indexed-default |
| **datetime-range-list-all**: timeWindows CONTAINS_ALL [2026-04-01 10:00:00, 2026-04-01 14:00:00] | PASS / PASS | 8262 / 8262 | 2503.167 / 588534.625 | 2908.084 / 603414.124 | 101 / 15 | 235.116x | direct-in |
| **limit-20**: category EQUAL [concert] | PASS / PASS | 20 / 20 | 1675.250 / 56.291 | 3705.125 / 76.042 | 101 / 101 | n/a | indexed-default |
| **prefix-range**: age band includes AA21 AND city3 | PASS / PASS | 2836 / 2836 | 149109.000 / 51449.334 | 153470.417 / 54005.000 | 20-21 / 56-58 | 0.345x | indexed-default |
| **range-all**: band CONTAINS_ALL [100, 900] | PASS / PASS | 4481 / 4481 | 18456.291 / 198762.791 | 20829.084 / 213547.000 | 101 / 15 | 10.769x | indexed-default |
| **range-equal**: band EQUAL [100-200] | PASS / PASS | 495 / 495 | 56.500 / 562.875 | 62.125 / 587.833 | 101 / 101 | 9.962x | indexed-default |
| **range-list-all**: bands CONTAINS_ALL [20, 170] | PASS / PASS | 12594 / 12594 | 6898.542 / 1300587.125 | 7169.583 / 1323077.376 | 101 / 15 | 188.531x | direct-in |
| **range-list-point**: duration includes 125 AND city3 | PASS / PASS | 2547 / 2547 | 4528.042 / 668133.500 | 5616.875 / 687296.417 | 101 / 15 | 147.555x | indexed-default |
| **range-not**: bands NOT_CONTAINS [125] | PASS / PASS | 68803 / 68803 | 44400.000 / 841792.667 | 48712.500 / 865574.625 | 60-64 / 15 | 18.959x | set-difference |
| **range-point**: capacity includes 250 AND expo | PASS / PASS | 9294 / 9294 | 47154.250 / 111789.041 | 49825.791 / 115323.334 | 49-67 / 27 | 2.371x | indexed-default |
| **timestamp-window**: start time June 1, 08:00 inclusive to 12:00 exclusive | PASS / PASS | 77 / 77 | 7601.042 / 112.875 | 8528.875 / 124.833 | 101 / 101 | 0.015x | indexed-default |
| **timestamps-all**: timestamps CONTAINS_ALL [2026-02-20 10:00:00, 2026-04-11 10:00:00] | PASS / PASS | 214 / 214 | 78.750 / 81560.458 | 84.916 / 86935.458 | 101 / 36-37 | 1035.688x | direct-in |
| **timestamps-either**: session pool[5] AND city3 | PASS / PASS | 461 / 461 | 355.084 / 67566.792 | 414.458 / 69855.333 | 101 / 44-45 | 190.284x | indexed-default |
| **typed-results**: region EQUAL [venue3] | PASS / PASS | 2577 / 2577 | n/a | n/a | 0 / 0 | n/a | not timed |

Diagnostic median timer-pair cost: Kiara 0 ns; VoltDB 375 ns (not subtracted).

## Publication limits and sources

This experiment supports statements about the specified versions, instrumented execution boundaries,
fixtures and best-tested SQL variants only. It does not establish a universally faster database.
It does not measure transactional write throughput, concurrency, durability, HA, distributed execution,
cold reads, current commercial VoltDB, or client-visible response latency.
Near-unity ratios and intervals overlapping one should not be presented as decisive wins.
This is a standalone harness, not JMH. Repetition on a dedicated host and independent review of the
schema, plans and instrumentation are recommended before making broader claims in a paper.

- [VoltDB procedure design guidance](https://docs.voltdb.com/UsingVoltDB/DesignProc.php)
- [Pinned legacy source: procedure execution-plan inspection](https://github.com/DBOS-project/voltdb/blob/663131f448f184b2be52a1b1a4478a63c476b4c6/src/frontend/org/voltdb/sysprocs/ExplainProc.java)
- [Exact AGPL server artifact and license declaration](https://repo.maven.apache.org/maven2/org/voltdb/voltdb/10.1.1/voltdb-10.1.1.pom)
- [Retail data attribution and preparation](../benchmarks/src/main/resources/README-retail.md)
