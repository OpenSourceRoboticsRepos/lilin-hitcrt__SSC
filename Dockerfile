# SSC: Semantic Scan Context for Large-Scale Place Recognition (IROS 2021) -- headless CPU demo.
#
# Builds two versions of SSC on Ubuntu 20.04 (PCL 1.10, OpenCV 4.2, yaml-cpp 0.6):
#   /opt/SSC        this checkout (latest upstream code, "further optimized" per the README)
#   /opt/SSC_paper  upstream commit c5bca98 (the version the README says reproduces the paper's table),
#                   fetched from GitHub at build time; its root CMakeLists lists sources that were never
#                   committed (gen_map.cpp, ...), so those targets are dropped here.
#
# Build:
#   docker build --build-arg JOBS=3 -t osrr/lilin-hitcrt__ssc:demo .
#
# Demo 1 (no data needed): eval_pair on the two bundled KITTI 08 scans + SemanticKITTI labels.
#   docker run --rm --cpus=3 --name osrr_ssc osrr/lilin-hitcrt__ssc:demo
#
# Demo 2 (paper Table I, one KITTI sequence): mount a dir DATA holding
#   DATA/dataset/sequences/<SEQ>/velodyne/*.bin   (KITTI odometry, docker/fetch_kitti_seq.py)
#   DATA/dataset/sequences/<SEQ>/labels/*.label   (SemanticKITTI GT labels, data_odometry_labels.zip)
#   DATA/pairs/neg_100/<SEQ>.txt                  (authors' pair list, from commit c5bca98 on GitHub)
#   docker run --rm --cpus=3 --name osrr_ssc -v DATA:/data -e SEQS=07 -e NPROC=3 osrr/lilin-hitcrt__ssc:demo
# Runs eval_seq of both SSC versions and a Scan Context baseline on the same pairs, prints
# F1max / EP next to the paper's values and ends with "[demo] RESULT: PASS|FAIL".
# Env: SEQS (default 07), NPROC (parallel eval_seq processes, default 3), MAX_PAIRS (0 = all),
#      VERSIONS ("latest paper"), SKIP_SC=1.
FROM ubuntu:20.04
ENV DEBIAN_FRONTEND=noninteractive OMP_NUM_THREADS=3
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake git ca-certificates libpcl-dev libopencv-dev libyaml-cpp-dev \
        python3 python3-numpy python3-sklearn python3-yaml \
    && rm -rf /var/lib/apt/lists/*
ARG JOBS=3
# Paper version (commit c5bca98).
ARG PAPER_COMMIT=c5bca98f2bab4fdb5f7c94640f5fc63821ee56f2
RUN git clone https://github.com/lilin-hitcrt/SSC.git /opt/SSC_paper && cd /opt/SSC_paper \
    && git checkout $PAPER_COMMIT \
    && sed -i '/gen_map\|gen_localmap\|show_localmap\|eval_localmap\|gen_full_map\|load_full_map/d' CMakeLists.txt \
    && mkdir build && cd build && cmake .. && make -j$JOBS && ls ../bin
# Latest version (this checkout).
COPY . /opt/SSC
RUN cd /opt/SSC && rm -rf build bin lib && mkdir build && cd build && cmake .. && make -j$JOBS && ls ../bin
WORKDIR /opt/SSC/bin
CMD ["bash", "/opt/SSC/docker/run_demo.sh"]
