#!/bin/bash
# SSC demo (headless). Always runs eval_pair on the bundled scan pair. If DATA holds a KITTI sequence
# (velodyne + SemanticKITTI labels + the authors' neg_100 pair list), it also runs eval_seq of the latest and
# of the paper version (commit c5bca98) plus a Scan Context baseline on the same pairs, and prints
# F1max / EP / recall@100%P next to the paper's Table I. Ends with "[demo] RESULT: PASS|FAIL".
#
# Env: DATA (default /data), SEQS (default 07), NPROC (default 3), MAX_PAIRS (0 = all pairs),
#      VERSIONS (default "latest paper"), SKIP_SC=1 to skip Scan Context.
set -eo pipefail
DATA=${DATA:-/data}; SEQS=${SEQS:-07}; NPROC=${NPROC:-3}; MAX_PAIRS=${MAX_PAIRS:-0}
VERSIONS=${VERSIONS:-latest paper}
OUT=${OUT:-$DATA/out}; WORK=/tmp/ssc; mkdir -p $WORK
D=/opt/SSC/docker
status=PASS
echo "[demo] host: $(nproc) cpus visible, load $(cut -d' ' -f1-3 /proc/loadavg)"

# ---- 1. bundled pair (KITTI 08 scans 720 / 1500, a reverse-direction revisit) ----
echo "[demo] eval_pair (latest) on bundled data/000720 vs data/001500:"
(cd /opt/SSC/bin && ./eval_pair) | tee $WORK/pair.txt
score=$(awk -F: '/^score/{print $2}' $WORK/pair.txt)
awk -v s="$score" 'BEGIN{exit !(s>0 && s<=1)}' || { echo "[demo] eval_pair gave no valid score"; status=FAIL; }

# ---- 2. KITTI sequence evaluation (paper Table I protocol, alpha = 100) ----
declare -A PAPER_SK=([00]="0.951/0.849" [02]="0.891/0.748" [05]="0.951/0.903" [06]="0.985/0.969" [07]="0.875/0.805" [08]="0.940/0.932")
declare -A PAPER_SC=([00]="0.750/0.609" [02]="0.782/0.632" [05]="0.895/0.797" [06]="0.968/0.924" [07]="0.662/0.554" [08]="0.607/0.569")
if [ ! -d "$DATA/dataset/sequences" ]; then
  echo "[demo] no KITTI data mounted at $DATA: skipping the sequence evaluation"
  echo "[demo] RESULT: $status"; exit 0
fi
mkdir -p "$OUT"
for SEQ in $SEQS; do
  VEL=$DATA/dataset/sequences/$SEQ/velodyne/; LAB=$DATA/dataset/sequences/$SEQ/labels/
  PAIRS=$DATA/pairs/neg_100/$SEQ.txt
  [ -d "$VEL" ] && [ -d "$LAB" ] && [ -f "$PAIRS" ] || { echo "[demo] missing data for seq $SEQ"; status=FAIL; continue; }
  if [ "$MAX_PAIRS" -gt 0 ]; then   # all positives + first negatives up to MAX_PAIRS (deterministic)
    awk '$3==1' "$PAIRS" > $WORK/pairs_$SEQ.txt
    awk -v k=$((MAX_PAIRS - $(wc -l < $WORK/pairs_$SEQ.txt))) '$3==0 && n++<k' "$PAIRS" >> $WORK/pairs_$SEQ.txt
  else
    cp "$PAIRS" $WORK/pairs_$SEQ.txt
  fi
  NP=$(wc -l < $WORK/pairs_$SEQ.txt)
  echo "[demo] seq $SEQ: $NP pairs ($(awk '$3==1' $WORK/pairs_$SEQ.txt | wc -l) positives), SemanticKITTI GT labels"
  ARGS=""
  for V in $VERSIONS; do
    if [ $V = paper ]; then ROOT=/opt/SSC_paper; CFG=config/config.yaml; else ROOT=/opt/SSC; CFG=config/config_kitti.yaml; fi
    # eval_seq reads ../config/<cfg> relative to its cwd: one work dir per process with its own eval_seq paths.
    rm -rf $WORK/p_* $WORK/chunk_*; split -d -n l/$NPROC $WORK/pairs_$SEQ.txt $WORK/chunk_
    t0=$(date +%s)
    for c in $WORK/chunk_*; do
      k=${c##*_}; W=$WORK/p_$k; mkdir -p $W/bin $W/config
      python3 - $ROOT/$CFG $W/$CFG "$VEL" "$LAB" "$c" "$W/out.txt" <<'PY'
import sys, yaml
src, dst, vel, lab, pairs, out = sys.argv[1:]
cfg = yaml.safe_load(open(src))
cfg['show'] = False
cfg['eval_seq'].update(cloud_path=vel, label_path=lab, pairs_file=pairs, out_file=out)
yaml.safe_dump(cfg, open(dst, 'w'), sort_keys=False)
PY
      (cd $W/bin && $ROOT/bin/eval_seq > $W/log.txt) &
    done
    wait
    cat $WORK/p_*/out.txt > "$OUT/ssc_${V}_$SEQ.txt"
    dt=$(( $(date +%s)-t0 ))
    echo "[demo] seq $SEQ: SSC ($V) $NP pairs in $dt s with $NPROC processes ($(awk -v t=$dt -v n=$NP -v p=$NPROC 'BEGIN{printf "%.1f", 1000*t*p/n}') ms/pair/process), load $(cut -d' ' -f1-3 /proc/loadavg)"
    [ "$(wc -l < "$OUT/ssc_${V}_$SEQ.txt")" -eq "$NP" ] || { echo "[demo] SSC ($V) output incomplete"; status=FAIL; }
    ARGS="$ARGS SSC-${V}_$SEQ=$OUT/ssc_${V}_$SEQ.txt"
  done
  if [ "${SKIP_SC:-0}" != 1 ]; then
    t0=$(date +%s)
    python3 $D/scan_context.py "$VEL" $WORK/pairs_$SEQ.txt "$OUT/sc_$SEQ.txt" | tail -1
    echo "[demo] seq $SEQ: Scan Context took $(( $(date +%s)-t0 )) s"
    ARGS="$ARGS ScanContext_$SEQ=$OUT/sc_$SEQ.txt"
  fi
  python3 $D/eval_pr.py $ARGS | tee $OUT/metrics_$SEQ.txt
  echo "[demo] seq $SEQ paper Table I (F1max/EP): Ours-SK ${PAPER_SK[$SEQ]:--}, SC ${PAPER_SC[$SEQ]:--}"
  for V in $VERSIONS; do
    f1=$(awk -v n="SSC-${V}_$SEQ" '$1==n{print $4}' $OUT/metrics_$SEQ.txt)
    awk -v f=$f1 'BEGIN{exit !(f>0.5)}' || { echo "[demo] SSC ($V) F1max $f1 too low"; status=FAIL; }
  done
done
echo "[demo] RESULT: $status"
