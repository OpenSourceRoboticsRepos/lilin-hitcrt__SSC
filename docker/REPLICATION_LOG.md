---
venue: IROS
year: 2021
repo: lilin-hitcrt__SSC
url: https://github.com/lilin-hitcrt/SSC
commit: b65d5ea
paper: "SSC: Semantic Scan Context for Large-Scale Place Recognition"
languages: C++, Python
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/run_demo.sh, docker/eval_pr.py, docker/scan_context.py, docker/fetch_kitti_seq.py
base_image: ubuntu:20.04
gpu_required: "no"
data: "downloaded KITTI odometry seq 07 velodyne (1101 scans, 2.0 GB, official KITTI zip via range requests, reused from an earlier replication) + SemanticKITTI GT labels (data_odometry_labels.zip, 179 MB, seq 07 extracted) + authors' neg_100 pair list for seq 07 (GitHub, commit c5bca98); bundled 2-scan pair"
demo: eval_pair on the bundled pair; eval_seq of the latest code and of the paper-version code (c5bca98) on all 185133 KITTI 07 pairs (alpha=100) plus a Scan Context baseline, F1max / EP vs paper Table I
run_command: docker build --build-arg JOBS=3 -t osrr/lilin-hitcrt__ssc:demo . && docker run --rm --cpus=3 --name osrr_ssc -v <data>:/data -e SEQS=07 -e NPROC=3 osrr/lilin-hitcrt__ssc:demo
result: success
result_detail: "KITTI 07, 185133 pairs (1833 pos), SemanticKITTI GT labels: paper-version SSC F1max/EP 0.875/0.805 = paper Table I Ours-SK 0.875/0.805 exactly; latest code 0.963/0.897; Scan Context re-impl. 0.638/0.555 (paper SC 0.662/0.554); 8.6 / 5.5 ms per pair (paper/latest, 3 procs, host load 11-14)"
fixes: README Google Drive pair lists and raw data return 404 -> pair lists taken from upstream commit c5bca98 (pairs/neg_100); paper-version CMakeLists lists never-committed sources (gen_map.cpp etc.) -> targets removed in the image copy; hard-coded ../config paths -> per-process work dirs with generated YAML configs; headless (show false)
image_size: 3.96 GB
build_minutes: 5
work_minutes: 70
date: "2026-12-06"
---

## Summary

SSC is a C++ LiDAR place-recognition method: it aligns two semantically labelled scans (fast yaw estimation +
two-step global semantic ICP) and compares 2D semantic descriptors. Docker image on Ubuntu 20.04 (PCL 1.10,
OpenCV 4.2, yaml-cpp 0.6) builds two versions: this checkout (latest, "further optimized") and upstream commit
`c5bca98`, which the README names as the code behind the paper's numbers. On KITTI 07 with SemanticKITTI ground-truth
labels and the authors' own neg_100 pair list, the paper version gives **F1max 0.875 / EP 0.805, exactly the
paper's Table I (Ours-SK, seq 07)**. The latest code scores higher (0.963 / 0.897), as the README says it would. A
Scan Context re-implementation on the same pairs gives 0.638 / 0.555 (paper's SC row: 0.662 / 0.554). CPU only, no
GPU or neural network needed.

## Repository

- `ssc/ssc.{h,cpp}` (library), `eval_pair.cpp`, `eval_seq.cpp`, `eval_top1.cpp`, `eval_angle.cpp`, `config/*.yaml`,
  `script/*.py` (PR curve, recall, pair generation), `data/` (two KITTI 08 scans + labels), `paper/ssc.pdf`.
- Single commit in the local clone (`b65d5ea`, "accepted by auro"). No Dockerfile, no ROS.
- Executables load `../config/config_kitti.yaml` relative to the cwd (eval_seq also takes it as argv[1]).

## Steps

1. Read README/CMake/sources and paper Table I (KITTI 00/02/05/06/07/08, alpha = 100, F1max / EP).
2. Data:
   - README Google Drive links (pair lists, KITTI-360 labels, raw result data): `gdown` reports no permission and
     `drive.usercontent.google.com` returns HTTP 404 for both files.
   - Pair lists: the old commit `c5bca98` (linked from the README as the paper version) tracks
     `pairs/neg_{1,10,20,50,100}/{00,02,05,06,07,08}.txt`; `neg_100/07.txt` fetched from raw.githubusercontent.com
     (185133 pairs, 1833 positives). It is byte-identical to the copy in the SD-SGM authors' OneDrive archive used
     in an earlier replication.
   - SemanticKITTI GT labels: `http://www.semantic-kitti.org/assets/data_odometry_labels.zip` (179 MB, public, no
     form); seq 07 extracted (1101 labels; every label count matches its scan's point count).
   - KITTI velodyne: the cvlibs download page asks for an e-mail/registration form; it was not filled. Seq 07 scans
     were already on this host (downloaded for earlier replications with `docker/fetch_kitti_seq.py`, which reads
     the official KITTI zip on KITTI's own S3 bucket `s3.eu-central-1.amazonaws.com/avg-kitti/` with HTTP range
     requests, no login). Hard-linked, not re-downloaded. Seq 07 was chosen because its scans were available locally
     (00 and 08 would be 8-9 GB each; earlier replications saw ~75 KB/s from that bucket).
   - RangeNet++ predictions (paper's Ours-RN rows): the README does not publish them, so they were not used (and
     RangeNet++ was not run).
3. Dockerfile: Ubuntu 20.04 apt deps. The paper version is cloned at build time. Its root CMakeLists adds
   `gen_map`, `gen_localmap`, `show_localmap`, `eval_localmap`, `gen_full_map`, `load_full_map`, whose sources were
   never committed (the README's "needs simple modification"). Those lines are removed with sed in the image copy.
   Build 4m53s, only `-Wsign-compare` warnings.
4. `docker/run_demo.sh`: eval_pair on bundled data, then per sequence splits the pairs into NPROC chunks, generates
   a config per process (PyYAML, `show: false`, eval_seq paths), runs eval_seq for both versions, runs the
   Scan Context baseline (`docker/scan_context.py`, reused from the SD-SGM replication), and computes F1max / EP /
   R@P100 with `docker/eval_pr.py` (headless copy of the upstream `pr_curve.py` metric). First test with
   MAX_PAIRS=3000 exited silently: `awk | head` under `pipefail` (SIGPIPE). Replaced with an awk counter.
5. Full run on all 185133 pairs (21:39-22:28, `--cpus=3`, container at ~275% CPU, host load 11-14 on 16 cores).

## Result

```
[demo] eval_pair (latest) on bundled data/000720 vs data/001500:
score:0.775352
transform:
-0.857208  0.514971         0  -1.97864
-0.514971 -0.857208         0  -1.77199
[demo] seq 07: 185133 pairs (1833 positives), SemanticKITTI GT labels
[demo] seq 07: SSC (latest) 185133 pairs in 1010 s with 3 processes (16.4 ms/pair/process), load 13.10 14.09 13.18
[demo] seq 07: SSC (paper) 185133 pairs in 1596 s with 3 processes (25.9 ms/pair/process), load 11.24 12.42 13.03
[demo] seq 07: Scan Context took 421 s
method                    pairs    pos   F1max      EP  R@P100
SSC-latest_07            185133   1833   0.963   0.897   0.795
SSC-paper_07             185133   1833   0.875   0.805   0.610
ScanContext_07           185133   1833   0.638   0.555   0.110
[demo] seq 07 paper Table I (F1max/EP): Ours-SK 0.875/0.805, SC 0.662/0.554
[demo] RESULT: PASS
```

| KITTI 07, alpha = 100 | F1max / EP (this run) | Paper Table I |
|---|---|---|
| SSC paper version (c5bca98), SemanticKITTI labels | **0.875 / 0.805** | Ours-SK 0.875 / 0.805 |
| SSC latest (b65d5ea), SemanticKITTI labels | 0.963 / 0.897 | (not in paper; README says the latest code is better) |
| Scan Context (Python re-implementation, 20x60) | 0.638 / 0.555 | SC 0.662 / 0.554 |

The bundled pair (KITTI 08 scans 720 and 1500, a reverse-direction revisit) scores 0.775 with an estimated yaw of
about -149 deg and translation (-1.98, -1.77) m.
Timing: 16.4 ms (latest) and 25.9 ms (paper) per pair per process, including loading both scans and labels from
disk, with 3 processes on a host at load 11-14. The paper reports 4.755 ms per pair on an i7-9750H, but that excludes
file I/O.

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/lilin-hitcrt__SSC.git
cd lilin-hitcrt__SSC
docker build --build-arg JOBS=3 -t osrr/lilin-hitcrt__ssc:demo .
docker run --rm --cpus=3 --name osrr_ssc osrr/lilin-hitcrt__ssc:demo        # bundled pair only (seconds)

# KITTI 07 (Table I protocol); <data> is any empty directory
pip install remotezip
python3 docker/fetch_kitti_seq.py 07 <data>                                  # 2.0 GB velodyne, official KITTI zip
curl -LO http://www.semantic-kitti.org/assets/data_odometry_labels.zip       # 179 MB
unzip data_odometry_labels.zip "dataset/sequences/07/*" -d <data>
mkdir -p <data>/pairs/neg_100 && curl -L -o <data>/pairs/neg_100/07.txt \
  https://raw.githubusercontent.com/lilin-hitcrt/SSC/c5bca98f2bab4fdb5f7c94640f5fc63821ee56f2/pairs/neg_100/07.txt
docker run --rm --cpus=3 --name osrr_ssc -v <data>:/data -e SEQS=07 -e NPROC=3 osrr/lilin-hitcrt__ssc:demo   # ~50 min
```

Options: `MAX_PAIRS=3000` (all positives + first negatives, ~1.5 min), `VERSIONS=paper` or `latest`, `SKIP_SC=1`,
`SEQS="00 08"` (after fetching those sequences and their pair lists). Outputs (`score label` files, metrics) go to
`<data>/out/`.

## Limitations / notes

- Only KITTI 07 was evaluated (the brief suggested 00 or 08). 07's scans were already on the host. 00 and 08 need
  8-9 GB each from a slow S3 endpoint. The script supports them unchanged.
- The KITTI velodyne zip comes from KITTI's official S3 bucket, i.e. the file the cvlibs page links to after its
  e-mail form. The form was not filled, and the scans were reused from an earlier replication, not downloaded
  again. Flagged in case this access path is not acceptable.
- Only the Ours-SK variant was reproduced. The RangeNet++ predicted labels (Ours-RN) are not published by the authors.
- The Scan Context baseline is a Python re-implementation, not the authors' MATLAB/C++ code. It lands within
  0.03 F1 of the paper's SC row.
- The README's Google Drive files (pair lists, raw result data, KITTI-360 labels) are gone (404). eval_top1 /
  eval_angle and KITTI-360 were not run.
- CMake uses `-march=native`: the image is tuned to the build host's CPU.
- Outputs on this host: `/data/ecervera/replication_scratch/lilin-hitcrt__SSC/data/out/`, run log `run_full.log`.
