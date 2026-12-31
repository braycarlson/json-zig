# Benchmarks

This page describes the methodology of the benchmarks, which compare json-zig with other JSON libraries for Zig, C++, Rust and Python. The results are in [results.md](results.md).

## Running the Benchmarks

Run these commands in the `bench` directory:

```sh
python3 build.py
python3 run.py
python3 chart.py
```

| Script | Description |
|---|---|
| `build.py` | Downloads the libraries, prepares the inputs and builds the drivers in `cache/`. |
| `run.py` | Measures the libraries and saves the measurements in `results/`. It takes more than an hour. |
| `chart.py` | Writes the tables to `results.md` and the charts to `assets/`. |

`run.py` uses CPU 2 for the measurements and monitors CPU 3, which is on the same core. If your CPU has a different layout, change `CPU_MEASURED` and `CPU_SIBLING` in `run.py`.

The published results were measured with these versions:

| Tool | Version |
|---|---|
| Linux | 7.0.0 |
| Zig | 0.17.0 |
| GCC | 15.2.0 |
| Clang | 21.1.8 |
| Rust | 1.99.0 |
| Python | 3.14.4 |
| uv | 0.13.7 |

## Workloads

| Workload | Description | Inputs |
|---|---|---|
| Parse into a document | The input is parsed into the document type of the library. | All inputs. |
| Decode into typed values | The input is decoded into the same models. Fields that are not in the models are skipped. | canada, twitter and twitter_varied. |
| Tokenize without building values | The input is tokenized, and no values are created. | All inputs. |
| Write a document | A document is written as compact JSON. | All inputs. |
| Encode typed values | The models are written as compact JSON, including the null fields. | canada, twitter and twitter_varied. |
| Python loads | The input is converted to Python objects. | All inputs. |
| Python dumps | Python objects are written as compact JSON. | All inputs. |

The twitter model contains the search metadata and the statuses, with their users and entities. It does not contain the retweeted status. The canada model contains the features, with their names and coordinates.

### Inputs

The inputs are from [simdjson-data](https://github.com/simdjson/simdjson-data) at commit `4197c42`, except for twitter_varied.json. `build.py` creates this file from twitter.json.

| Input | Size | Description |
|---|---:|---|
| canada.json | 2.25 MB | The border of Canada in GeoJSON, which is mostly floating-point numbers. |
| citm_catalog.json | 1.73 MB | A ticket catalog with many small objects, integer keys and French text. |
| github_events.json | 65 KB | A page of events from the GitHub API. |
| gsoc-2018.json | 3.33 MB | The projects of Google Summer of Code 2018, which are mostly long strings. |
| marine_ik.json | 2.98 MB | A three.js model with long arrays of floating-point numbers. |
| mesh.json | 724 KB | A mesh with floating-point positions and integer indices. |
| numbers.json | 150 KB | An array of floating-point numbers. |
| twitter.json | 632 KB | A Twitter search result with a large amount of Japanese text. |
| twitter_varied.json | 18.9 MB | A list of 3,000 statuses with random strings, numbers and booleans. The strings include escapes, emoji and CJK text. |
| update-center.json | 533 KB | The update center of Jenkins, which is mostly strings. |

### Implementations

| Implementation | Version | Interfaces |
|---|---|---|
| json-zig | This repository. | `json.Document`, `json.decode`, `json.encode`, `json.Tokenizer` and the `json_zig` Python module. |
| std.json | Zig 0.17.0 | `std.json.Scanner`, `parseFromSliceLeaky` and `std.json.Stringify`. |
| simdjson | 5.1.1 | The DOM parser and serializer, and an On-Demand reader for the models. |
| yyjson | 0.13.0 | `yyjson_read_opts` in situ with a pool allocator, and `yyjson_write_buf`. The raw numbers rows store the numbers as text. |
| RapidJSON | Commit `297637b` | `GenericDocument::ParseInsitu` with a memory pool, and `Writer`. |
| Glaze | 9.1.0 | `glz::read` and `glz::write`. |
| serde_json | 1.0.154 | `from_str`, `to_writer`, `Value` and `IgnoredAny`. |
| sonic-rs | 0.5.10 | `from_slice`, `to_writer` and `Value`. |
| simd-json | 0.19.0 | The tape for documents, the tape with serde for the models, and `BorrowedValue` for the writer. |
| orjson | 3.13.0 | `orjson.loads` and `orjson.dumps`. |
| msgspec | 0.22.0 | `msgspec.json.Decoder` and `msgspec.json.Encoder`, which are reused. |
| pysimdjson | 7.0.2 | `simdjson.Parser` with `recursive=True`, which is reused. It is only used for loads. |
| python-rapidjson | 1.26 | `rapidjson.loads` and `rapidjson.dumps`. |
| ujson | 6.1.0 | `ujson.loads` and `ujson.dumps`. |
| json | CPython 3.14.4 | `json.loads` and `json.dumps`. |

## Measurements

Each measurement runs in a new process that is pinned to one CPU. The driver reads the input and performs three warm-up iterations. The operation is then measured at least 20 times over at least one second. The result is the fastest iteration.

The fastest iteration is used because it has less variance than the median. For example, the five medians of the ReleaseSafe writer for canada.json are between 318 and 362 µs, and the five fastest iterations are between 310 and 312 µs.

The measurements are repeated in five rounds, and the order is randomized in each round. The tables contain the median of the five results.

A measurement is repeated if it is disturbed by other processes. This applies if the driver has more than 20 involuntary context switches, or if the utilization of CPU 3 exceeds 5%. A measurement has up to six attempts. The attempts, the context switches and the utilization of CPU 3 are saved in `results/measurements.csv`.

The throughput of a reader is the size of the input divided by the time. The output of the writers has a different length for each library, and the median length is divided by the time instead. The charts display the geometric mean of the inputs.

Each driver also returns a checksum of the values. `chart.py` stops if the checksums of two libraries are different. The Python driver compares the objects with the result of the `json` module.

## Configuration

The libraries have their default options, except for these changes:

| Subject | Description |
|---|---|
| Numbers | serde_json is built with `float_roundtrip`, and RapidJSON uses `kParseFullPrecisionFlag`. Without these options, some numbers in canada.json are not rounded correctly. |
| Validation | RapidJSON uses `kParseValidateEncodingFlag`, and Glaze uses `validate_skipped` and `validate_trailing_whitespace`. The input of serde_json is validated with `std::str::from_utf8`, because `from_slice` does not validate the UTF-8 in skipped strings. |
| Memory | The time to free a result is not included. Buffers are reused by simdjson, simd-json, yyjson, RapidJSON, std.json and json-zig. The `Value` types of serde_json and sonic-rs allocate new memory for each iteration. |
| Input copies | simd-json, yyjson and RapidJSON modify the input. They receive a new copy before each iteration, and the time to copy it is not included. |
| Allocators | The default allocator is used. The simd-json README recommends mimalloc, which is not used. |
| Compilers | The code is built for the native CPU. The C and C++ libraries are built with GCC and Clang at `-O3`, and RapidJSON with `RAPIDJSON_SSE42`. The Rust driver uses fat LTO and one codegen unit. The runtime detection of simd-json is disabled. |
| Alignment | Functions are aligned to 64 bytes. Without this alignment, an unrelated change to a driver can affect the performance of a library. One change made the serde_json writer 25% slower. |
| Zig | json-zig is built with ReleaseFast, ReleaseSafe and ReleaseSafe for the x86-64 baseline. std.json is built with ReleaseFast. |
| Python | The input is `bytes`, and the output is UTF-8 without `\u` escapes. json-zig is the ReleaseFast wheel from `python`. The other modules are the wheels from PyPI, except for pysimdjson, which is built from source. |

## Limitations

- json-zig stores a number as text, and converts it when you read it. This makes the document parser faster for canada, marine_ik, mesh and numbers. The yyjson raw numbers rows do the same.
- The document writers of json-zig and yyjson raw numbers copy the text of the numbers.
- Glaze writes to the object from the previous iteration and reuses the memory of its strings and vectors. json-zig and std.json reset their memory before each iteration. The other decoders allocate new values.
- The On-Demand reader of simdjson does not validate the numbers, literals and brackets in skipped values.
- The json and ujson modules accept an encoded surrogate. ujson also accepts a control character in a string and a number with a leading zero.
- The results are from one CPU. The ranking can be different on another CPU.
- The benchmarks were written by the author of json-zig. If you find a mistake, open an issue or a pull request.

## Validation

Before the measurements, `run.py` tests each reader with eight invalid copies of twitter.json. A reader that accepts one of them is marked with an asterisk in the charts and tables. The results are in the [validation table](results.md#validation).

| Case | Description |
|---|---|
| `string_utf8` | The byte 0xFF in the text of a status. |
| `string_surrogate` | An encoded surrogate (ED A0 80) in the text of a status. |
| `skipped_utf8` | The byte 0xFF in a skipped string. |
| `skipped_control` | The byte 0x01 in a skipped string. |
| `skipped_number` | The number `01` in a skipped object. |
| `skipped_literal` | The literal `fals` in a skipped field. |
| `skipped_bracket` | The mismatched brackets `[1}` in a skipped object. |
| `trailing` | The character `x` after the end of the document. |
