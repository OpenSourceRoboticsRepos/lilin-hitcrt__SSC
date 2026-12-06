# CLAUDE.md

## What this is

SSC (Semantic Scan Context), IROS 2021 (Li et al.), extended in Autonomous Robots 2022. A LiDAR place-recognition
descriptor for semantically labelled scans (KITTI/SemanticKITTI format: `.bin` float32 x,y,z,i + `.label` uint32).
Per pair of scans it: (1) projects the labelled cloud to a polar grid, (2) estimates the relative yaw with the
"fast yaw" step and then (x, y) with a two-step global semantic ICP, (3) builds the 2D semantic descriptor
(24 rings x 360 sectors over 5-50 m in this version; each bin keeps the label of highest priority in
`order_vec`: traffic-sign > pole > trunk > fence > building > vegetation > ground classes; vehicles and
persons are ignored) of the aligned clouds and
(4) scores them by the fraction of non-empty bins with equal labels (paper Eq. 9). Output: similarity score in
[0,1] and a 4x4 relative transform.

Pure C++14 library + small eval executables; Python scripts for plotting. No ROS, no GPU, no neural network
(labels come from SemanticKITTI ground truth or from an external segmentation network such as RangeNet++).

## Layout

- `ssc/ssc.{h,cpp}`: the whole method (class `SSC`, built as shared lib `libssc`).
- `eval_pair.cpp`: score + transform of one pair (paths in `config/config_kitti.yaml`, default the bundled
  `data/000720` / `data/001500`, KITTI 08 scans with SemanticKITTI labels).
- `eval_seq.cpp`: reads a pair list (`scan1 scan2 label`), writes `score label` per line (input of
  `script/pr_curve.py`). Takes the config path as argv[1], default `../config/config_kitti.yaml`.
- `eval_top1.cpp`: top-k retrieval over a whole sequence with poses (writes candidate lists for `script/recall.py`).
- `eval_angle.cpp`: yaw estimate check.
- `config/config_kitti.yaml` / `config_kitti360.yaml`: paths (author's machine, `/media/l/...`), flags
  (`show`, `remap`, `rotate`, `occlusion`) and the SemanticKITTI label maps.
- `script/`: `pr_curve.py` (F1max), `recall.py`, `gen_pairs.py` (pairs from poses: positive < 3 m and > 50
  frames apart, negative > 20 m), and `00.txt...08.txt` (top-k candidate lists).
- The README's Google Drive links (pair lists, KITTI-360 labels, raw result data) returned 404 in Dec 2026. The
  pair lists are also in the old commit `c5bca98` under `pairs/neg_<alpha>/<SEQ>.txt`.

## Build

Deps: PCL, OpenCV 4, yaml-cpp. `mkdir build && cd build && cmake .. && make -j3` -> `bin/eval_*`, `lib/libssc.so`.
Executables load `../config/...` relative to the cwd, so run them from `bin/`. CMake uses `-march=native`.

## Docker (replication)

- `Dockerfile` (Ubuntu 20.04: PCL 1.10, OpenCV 4.2, yaml-cpp 0.6) builds this checkout in `/opt/SSC` and the
  paper version (upstream commit `c5bca98`, cloned at build time, non-existent targets removed from its CMakeLists)
  in `/opt/SSC_paper`.
- `docker/run_demo.sh` (default CMD): eval_pair on the bundled pair; then, if `/data` holds
  `dataset/sequences/<SEQ>/{velodyne,labels}` and `pairs/neg_100/<SEQ>.txt`, eval_seq for both versions (pairs split
  over NPROC processes, each with a generated config) + Scan Context baseline, then F1max / EP / R@P100 by
  `docker/eval_pr.py` next to the paper's Table I. Ends with `[demo] RESULT: PASS|FAIL`.
- `docker/scan_context.py`: Python Scan Context re-implementation (20x60, 80 m) for the baseline.
- `docker/fetch_kitti_seq.py`: fetch one KITTI odometry sequence from the official KITTI zip with HTTP range requests.

```
docker build --build-arg JOBS=3 -t osrr/lilin-hitcrt__ssc:demo .
docker run --rm --cpus=3 --name osrr_ssc osrr/lilin-hitcrt__ssc:demo                       # bundled pair only
docker run --rm --cpus=3 --name osrr_ssc -v <data>:/data -e SEQS=07 osrr/lilin-hitcrt__ssc:demo  # KITTI 07
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/lilin-hitcrt__ssc:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/lilin-hitcrt__ssc:demo osrr/lilin-hitcrt__ssc:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
