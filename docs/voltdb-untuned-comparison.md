# **Kiara DB versus generic-index VoltDB CE: query-execution benchmark**

This separate baseline compares Kiara 2.0.16 with legacy AGPL VoltDB CE 10.1.1.
"Untuned" means **generic indexes retained**, not an index-free database.
Historical tuned and end-to-end evidence is preserved.

[Raw evidence](../benchmarks/voltdb-untuned-comparison.json) |
[Reproduction](../benchmarks/voltdb/README.md)

## Physical design and fixed SQL

- Retain the original primary-key, scalar, scalar-bound, list owner, text, number and
  lower-first interval indexes. Retain the required routing primary key.
- Remove all nine workload-specific record compound indexes, the upper-first list
  interval index, and the additional wide scalar covering index.
- Use exactly one predetermined SQL translation per scenario, without explicit join
  order or measured candidate selection. Historical queries use the original adapter
  compiler. Wide queries use the shared set-intersection translation, falling back to
  the original compiler when no intersection is applicable. This fixed translation
  is **not necessarily the same SQL as generic SQLite** and is not selected by timing.
- Preflight compiles procedures, checks results and records plans; it gathers no timing
  samples. Final plans must match preflight after generated-name normalization.
  Parameterized wide templates are reused with each scenario's actual arguments.
- Precompiled read-only single-partition procedures, replicated benchmark data and a
  partitioned routing table are retained. These deliberately favorable execution
  choices remain configured; "untuned" does not mean all server settings are defaults.

## Timing, protocol and exclusions

Kiara measures query execution plus eager Java result maps. VoltDB measures server-side
voltQueueSQL/voltExecuteSQL and VoltTable creation, excluding transport and client decoding.
Output representations and timing boundaries differ. Builds, SQL compilation, validation
and adapter preparation are excluded. No timer overhead or estimated transport is subtracted.
Both engines are freshly measured; no historical Kiara samples are reused.

Each worker has four CPU quota, 8 GiB memory and a 1-4 GiB Java heap. Workers use JDK 21;
legacy VoltDB uses JDK 11. Server restart precedes every VoltDB trial; engine order alternates,
with seeded scenario shuffles. Warmup is at least ten calls and one second; measurement
uses 15-101 calls and a three-second acquisition budget that the minimum may exceed.
Five trials per engine are the full protocol; one-trial smoke runs are not publication results.
Original retail/catalog/schedule fixtures and separate wide 2/4/8/12/16-field filters are
included according to the dataset inventory below. Wide EITHER/ALL collection predicates
request two distinct values, targeting 0.1%, 1% and 10% selectivity. Width is not isolated
from data type, join count or predicate mix; scalar-only controls stop at eight attributes.

The unchanged native VoltDB SQL timeout can interrupt correctness checks, warmup or sampling.
Such outcomes are QUERY_TIMEOUT with no matches or usable latency; partial samples are
discarded. Client/catalog timeouts and other errors abort, rather than becoming query losses.
Kiara does not have an equivalent native server timeout, so **no symmetric deadline-win
endpoint or timeout-derived speedup is claimed**. Mixed or unanimous query timeouts exclude
the scenario from aggregate latency ratios. Preflight timeouts are recorded but are not
measured trial outcomes. Decimal discrepancies, unsupported text modes, typed-only results
and limited non-equivalent subsets remain disclosed and excluded as in the tuned experiment.

## Results

V/K above one favors Kiara; below one favors VoltDB. Ratios use medians of trial p50s,
then an equal-query geometric mean over scenarios completed comparably in every trial.
The exploratory 95% interval resamples whole trials 5,000 times with the fixed Java seed;
it is not a generalization guarantee. Near-unity differences are not decisive evidence.

| Dataset | Trials per engine | Equivalent queries | V/K aggregate ratio | Exploratory 95% interval | Lower median K / V | VoltDB timeout entries |
| --- | ---: | ---: | ---: | --- | ---: | ---: |
| retail-3788 | 5 | 5 | 537.591x | 466.837-548.803x | 5 / 0 | 0 |
| catalog-10000 | 5 | 21 | 33.857x | 32.640-34.839x | 21 / 0 | 0 |
| catalog-100000 | 5 | 21 | 13.973x | 13.798-14.397x | 21 / 0 | 0 |
| schedule-10000 | 5 | 21 | 48.113x | 44.330-53.539x | 19 / 2 | 0 |
| schedule-100000 | 5 | 21 | 23.545x | 21.776-24.239x | 18 / 3 | 0 |

Generated: 2026-12-14T07:39:17.896111Z.

## Per-query evidence

Times are microseconds, medians of trial p50s/p95s, not pooled percentiles. Any timeout makes the paired latency display n/a; see the raw per-trial outcomes.

### retail-3788

Fixture SHA-256: `04e397cbe48dcf487b9dfbdb8e5e47e587ae6160fa1bd0115af29582525c6234`.

| Query | Status K / V across trials | p50 us K / V | p95 us K / V | V/K |
| --- | --- | ---: | ---: | ---: |
| decimal-between-japan | KNOWN_DECIMAL_TRUNCATION / PASS | 13.917 / 2477.709 | 16.083 / 2676.542 | n/a |
| decimal-lt | KNOWN_DECIMAL_TRUNCATION / PASS | 0.125 / 177.875 | 0.167 / 205.500 | n/a |
| keyword-stem | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-typo | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| markets-all | PASS / PASS | 16.041 / 48175.042 | 18.083 / 50738.125 | 3003.244x |
| markets-either | PASS / PASS | 64.167 / 34193.208 | 73.625 / 35796.834 | 532.878x |
| markets-not | PASS / PASS | 41.500 / 222501.834 | 44.125 / 232056.292 | 5361.490x |
| one-edit-suggestion | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| prefix-predictions | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| projection | PASS / PASS | 22.042 / 3627.708 | 23.500 / 3911.167 | 164.582x |
| units-gte | PASS / PASS | 1.334 / 42.416 | 2.042 / 64.750 | 31.796x |
### catalog-10000

Fixture SHA-256: `383a988f19108a3700f55a21303fa6fe4b1c88f1945e175c409b8a0134c27a13`.

| Query | Status K / V across trials | p50 us K / V | p95 us K / V | V/K |
| --- | --- | ---: | ---: | ---: |
| and-three | PASS / PASS | 61.709 / 272.167 | 68.875 / 287.709 | 4.410x |
| boolean-sale | PASS / PASS | 27.250 / 2169.375 | 32.583 / 2380.000 | 79.610x |
| brand-equal | PASS / PASS | 14.042 / 220.291 | 14.917 / 233.666 | 15.688x |
| decimal-equal | KNOWN_DECIMAL_TRUNCATION / PASS | 1.750 / 20.541 | 2.333 / 29.167 | n/a |
| decimal-gte | KNOWN_DECIMAL_TRUNCATION / PASS | 7.875 / 89.459 | 9.416 / 104.666 | n/a |
| decimal-lte | KNOWN_DECIMAL_TRUNCATION / PASS | 24.250 / 345.875 | 26.084 / 366.417 | n/a |
| enum-tier | PASS / PASS | 282.458 / 7012.542 | 344.500 / 7469.000 | 24.827x |
| keyword-discovery | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-filtered | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-punctuation | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-stem | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-typo | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| limit-20 | PASS / PASS | 451.125 / 54.667 | 482.375 / 71.417 | n/a |
| long-views | PASS / PASS | 1.916 / 35.833 | 2.375 / 50.042 | 18.702x |
| one-edit-suggestion | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| prefix-predictions | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| projection | PASS / PASS | 24.917 / 326.500 | 27.167 / 339.792 | 13.104x |
| region-in | PASS / PASS | 324.417 / 10655.459 | 340.959 / 11021.375 | 32.845x |
| sizes-all | PASS / PASS | 23.250 / 15449.083 | 25.625 / 16623.916 | 664.477x |
| sizes-either | PASS / PASS | 115.875 / 27998.042 | 137.834 / 29235.000 | 241.623x |
| stars-between | PASS / PASS | 386.250 / 3879.667 | 457.583 / 4267.583 | 10.044x |
| stars-gt | PASS / PASS | 185.958 / 1290.917 | 195.416 / 1387.958 | 6.942x |
| stars-gte | PASS / PASS | 405.416 / 2509.333 | 434.583 / 2713.041 | 6.190x |
| stars-lt | PASS / PASS | 182.042 / 2318.083 | 200.041 / 2688.500 | 12.734x |
| stars-lte | PASS / PASS | 388.583 / 4542.250 | 410.500 / 5281.417 | 11.689x |
| status-not-equal | PASS / PASS | 645.917 / 15917.875 | 687.833 / 16368.084 | 24.644x |
| supplier-known | PASS / PASS | 43.750 / 420.750 | 49.375 / 445.083 | 9.617x |
| supplier-null | PASS / PASS | 41.375 / 963.750 | 47.000 / 987.458 | 23.293x |
| tags-all | PASS / PASS | 12.166 / 56590.208 | 12.792 / 59178.084 | 4651.505x |
| tags-either | PASS / PASS | 276.000 / 52515.042 | 292.791 / 55423.167 | 190.272x |
| tags-either-null | PASS / PASS | 12.292 / 5158.459 | 13.292 / 5757.625 | 419.660x |
| tags-exclude | PASS / PASS | 41480.708 / 236303.792 | 44082.708 / 243974.000 | 5.697x |
| typed-results | PASS / PASS | n/a | n/a | n/a |
### catalog-100000

Fixture SHA-256: `cb4a74653fef3a19dabbff894b67aeb6986e7ad9b271489c68563e3ff6e8c5d4`.

| Query | Status K / V across trials | p50 us K / V | p95 us K / V | V/K |
| --- | --- | ---: | ---: | ---: |
| and-three | PASS / PASS | 1884.500 / 2566.292 | 2341.875 / 2839.959 | 1.362x |
| boolean-sale | PASS / PASS | 554.166 / 22098.834 | 611.333 / 24132.791 | 39.878x |
| brand-equal | PASS / PASS | 187.708 / 2221.041 | 219.208 / 2557.916 | 11.832x |
| decimal-equal | KNOWN_DECIMAL_TRUNCATION / PASS | 17.167 / 30.167 | 18.750 / 43.250 | n/a |
| decimal-gte | KNOWN_DECIMAL_TRUNCATION / PASS | 86.708 / 709.375 | 97.084 / 744.208 | n/a |
| decimal-lte | KNOWN_DECIMAL_TRUNCATION / PASS | 395.041 / 3390.125 | 415.750 / 3883.541 | n/a |
| enum-tier | PASS / PASS | 9338.000 / 70931.542 | 9882.583 / 74209.458 | 7.596x |
| keyword-discovery | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-filtered | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-punctuation | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-stem | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| keyword-typo | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| limit-20 | PASS / PASS | 14408.875 / 64.292 | 14911.500 / 88.875 | n/a |
| long-views | PASS / PASS | 20.958 / 180.250 | 22.250 / 203.292 | 8.601x |
| one-edit-suggestion | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| prefix-predictions | UNSUPPORTED / UNSUPPORTED | n/a | n/a | n/a |
| projection | PASS / PASS | 309.708 / 3099.500 | 324.667 / 3716.208 | 10.008x |
| region-in | PASS / PASS | 9240.875 / 106734.333 | 9872.833 / 109605.458 | 11.550x |
| sizes-all | PASS / PASS | 583.166 / 172714.125 | 690.417 / 176658.667 | 296.166x |
| sizes-either | PASS / PASS | 3177.416 / 321601.292 | 3405.333 / 335561.542 | 101.215x |
| stars-between | PASS / PASS | 11775.292 / 39239.958 | 12693.084 / 41763.959 | 3.332x |
| stars-gt | PASS / PASS | 5239.250 / 13049.125 | 6477.958 / 14634.416 | 2.491x |
| stars-gte | PASS / PASS | 12778.292 / 27543.917 | 13519.167 / 29834.125 | 2.156x |
| stars-lt | PASS / PASS | 4691.375 / 24555.792 | 5457.667 / 26075.708 | 5.234x |
| stars-lte | PASS / PASS | 11853.750 / 49181.750 | 13317.042 / 54091.167 | 4.149x |
| status-not-equal | PASS / PASS | 19186.042 / 155281.959 | 21784.250 / 162291.458 | 8.093x |
| supplier-known | PASS / PASS | 1367.250 / 3906.583 | 1452.083 / 4368.208 | 2.857x |
| supplier-null | PASS / PASS | 938.041 / 10113.583 | 1047.958 / 11396.417 | 10.782x |
| tags-all | PASS / PASS | 258.458 / 630155.959 | 277.625 / 648429.542 | 2438.137x |
| tags-either | PASS / PASS | 8540.250 / 581274.750 | 9194.250 / 597184.292 | 68.063x |
| tags-either-null | PASS / PASS | 198.875 / 60496.083 | 230.250 / 62820.334 | 304.191x |
| tags-exclude | PASS / PASS | 1662585.751 / 2630063.293 | 1678119.084 / 2647569.043 | 1.582x |
| typed-results | PASS / PASS | n/a | n/a | n/a |
### schedule-10000

Fixture SHA-256: `6e5b27872478957ea3152380c0eb705acb26179e3702441d3986a3e6d346575c`.

| Query | Status K / V across trials | p50 us K / V | p95 us K / V | V/K |
| --- | --- | ---: | ---: | ---: |
| combined-four-fields | PASS / PASS | 1148.333 / 9137.084 | 1173.708 / 10024.000 | 7.957x |
| date-between | PASS / PASS | 326.750 / 1017.625 | 347.166 / 1055.709 | 3.114x |
| date-equal | PASS / PASS | 2.959 / 62.000 | 3.750 / 73.416 | 20.953x |
| date-gt | PASS / PASS | 4.083 / 60.458 | 4.708 / 89.209 | 14.807x |
| date-range | PASS / PASS | 12052.458 / 11208.083 | 13168.458 / 11921.708 | 0.930x |
| date-range-list | PASS / PASS | 14.209 / 156288.250 | 15.917 / 162191.208 | 10999.243x |
| date-range-null | PASS / PASS | 281.000 / 2148.375 | 300.167 / 2560.250 | 7.645x |
| dates-all | PASS / PASS | 4.125 / 39166.208 | 5.791 / 41860.458 | 9494.838x |
| dates-either | PASS / PASS | 25.375 / 6031.625 | 29.167 / 6308.917 | 237.700x |
| datetime-range | PASS / PASS | 123.542 / 5573.250 | 134.542 / 6290.125 | 45.112x |
| datetime-range-list-all | PASS / PASS | 119.667 / 68801.000 | 131.875 / 71038.625 | 574.937x |
| limit-20 | PASS / PASS | 94.375 / 48.458 | 105.167 / 59.000 | n/a |
| prefix-range | PASS / PASS | 4874.292 / 6784.666 | 5338.958 / 7951.625 | 1.392x |
| range-all | PASS / PASS | 1128.500 / 18142.250 | 1158.792 / 19782.875 | 16.076x |
| range-equal | PASS / PASS | 4.875 / 80.250 | 5.458 / 95.917 | 16.462x |
| range-list-all | PASS / PASS | 256.708 / 230512.709 | 269.167 / 236039.459 | 897.957x |
| range-list-point | PASS / PASS | 241.750 / 58692.583 | 253.792 / 61170.042 | 242.782x |
| range-not | PASS / PASS | 1873.917 / 287191.334 | 2613.250 / 295294.125 | 153.257x |
| range-point | PASS / PASS | 3186.083 / 10148.750 | 3479.583 / 10932.334 | 3.185x |
| timestamp-window | PASS / PASS | 336.333 / 32.459 | 376.708 / 49.042 | 0.097x |
| timestamps-all | PASS / PASS | 7.042 / 38696.791 | 7.584 / 40651.500 | 5495.142x |
| timestamps-either | PASS / PASS | 19.458 / 5651.625 | 21.250 / 5999.458 | 290.453x |
| typed-results | PASS / PASS | n/a | n/a | n/a |
### schedule-100000

Fixture SHA-256: `c5665efceaaa727ba5404e8fa9482139c56ea1712b6aa59ce3bb4bcd30bf8d03`.

| Query | Status K / V across trials | p50 us K / V | p95 us K / V | V/K |
| --- | --- | ---: | ---: | ---: |
| combined-four-fields | PASS / PASS | 53443.542 / 102353.583 | 56028.667 / 108612.542 | 1.915x |
| date-between | PASS / PASS | 5350.792 / 9681.667 | 5442.583 / 10816.709 | 1.809x |
| date-equal | PASS / PASS | 25.291 / 325.333 | 26.916 / 366.959 | 12.864x |
| date-gt | PASS / PASS | 50.291 / 410.208 | 54.333 / 435.416 | 8.157x |
| date-range | PASS / PASS | 1002942.750 / 116288.291 | 1006567.209 / 120500.500 | 0.116x |
| date-range-list | PASS / PASS | 180.667 / 1693378.335 | 197.250 / 1720520.250 | 9372.926x |
| date-range-null | PASS / PASS | 7475.833 / 23261.792 | 8300.834 / 25178.417 | 3.112x |
| dates-all | PASS / PASS | 70.250 / 438554.833 | 75.917 / 457943.458 | 6242.773x |
| dates-either | PASS / PASS | 487.875 / 72470.916 | 557.333 / 74781.959 | 148.544x |
| datetime-range | PASS / PASS | 2557.292 / 59395.500 | 3344.834 / 62373.583 | 23.226x |
| datetime-range-list-all | PASS / PASS | 2634.125 / 711045.500 | 3117.375 / 728173.292 | 269.936x |
| limit-20 | PASS / PASS | 1651.875 / 55.959 | 1730.917 / 74.000 | n/a |
| prefix-range | PASS / PASS | 150464.792 / 77886.708 | 152819.333 / 82275.375 | 0.518x |
| range-all | PASS / PASS | 17491.792 / 200681.583 | 21681.250 / 210157.042 | 11.473x |
| range-equal | PASS / PASS | 55.625 / 575.375 | 61.375 / 594.750 | 10.344x |
| range-list-all | PASS / PASS | 6938.167 / 2552868.668 | 7807.792 / 2572312.126 | 367.946x |
| range-list-point | PASS / PASS | 4434.917 / 668669.959 | 5428.125 / 683074.375 | 150.774x |
| range-not | PASS / PASS | 44480.375 / 3255601.835 | 49476.958 / 3284118.085 | 73.192x |
| range-point | PASS / PASS | 47499.750 / 111756.042 | 50301.750 / 116859.667 | 2.353x |
| timestamp-window | PASS / PASS | 7758.542 / 112.167 | 8413.375 / 119.042 | 0.014x |
| timestamps-all | PASS / PASS | 77.667 / 438386.959 | 84.167 / 454329.333 | 5644.443x |
| timestamps-either | PASS / PASS | 357.375 / 67355.000 | 414.334 / 69183.584 | 188.471x |
| typed-results | PASS / PASS | n/a | n/a | n/a |

## Interpretation limits

Results describe the specified fixtures, versions, generic physical design and adapters,
not universal database superiority. The baseline measures warm single-reader queries, not
writes, indexing efficiency, disk-backed reads, durability, concurrency, HA or distributed
scalability. The shared host and legacy JDK difference are confounders. Repeat on dedicated
hardware and review native plans before broader publication claims. Incomplete runs are not
completed comparisons; smoke measurements must not be cited as full-size results.
