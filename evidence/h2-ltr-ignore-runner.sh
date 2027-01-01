#!/bin/bash
sysctl -w debug.pmcdump.ltr_ignore=0 >/dev/null 2>&1
trap 'sysctl -w debug.pmcdump.ltr_ignore=0 >/dev/null 2>&1' EXIT TERM INT
echo $$ > /tmp/h2-ltr-runner.pid
echo "RUNNING" > /tmp/h2-ltr-status.txt

get_prop() {
  ioreg -r -c "$1" -l -w0 | sed -n "s/.*\"$2\" = //p" | head -1
}
get_pmc_reg() {
  python3 -c '
import subprocess,re,struct,sys
out=subprocess.run(["ioreg","-r","-c","PMCDump","-l","-w0"],capture_output=True,text=True).stdout
m=re.search(r"\"pmc-regs\" = <([0-9a-f]+)>",out)
if m:
    raw=bytes.fromhex(m.group(1))
    print(struct.unpack_from("<I",raw,'"$1"')[0])
else:
    print(0)
'
}

for k in 1 2 3; do
  if [ "$k" -gt 1 ]; then
    echo "Round $((k-1)) 已完成（LTR_IGNORE 已恢复 0），30 秒后布防第 $k 轮…" > /tmp/h2-ltr-status.txt
    sleep 30
  else
    sleep 5
  fi
  sysctl -w debug.pmcdump.ltr_ignore=524223 >/dev/null
  SC_BASE=$(get_prop S0ixStandby "Sleep count"); SC_BASE=${SC_BASE:-0}
  RES_PRE=$(get_prop S0ixStandby "Total residency us"); RES_PRE=${RES_PRE:-0}
  HW_PRE=$(get_pmc_reg 0x193C); HW_PRE=${HW_PRE:-0}
  echo "布防第 $k 轮（当前 Sleep count=$SC_BASE，LTR_IGNORE=524223）→ 请合盖，睡满 3 分钟后开盖" > /tmp/h2-ltr-status.txt

  # Poll while awake (process suspends automatically during S0ix)
  while true; do
    sleep 2
    SC_NOW=$(get_prop S0ixStandby "Sleep count"); SC_NOW=${SC_NOW:-0}
    if [ "$SC_NOW" != "$SC_BASE" ] && [ "$SC_NOW" -gt "$SC_BASE" ] 2>/dev/null; then
      sysctl -w debug.pmcdump.ltr_ignore=0 >/dev/null
      break
    fi
    # Re-assert in case anything touches it
    LTR_READ=$(sysctl -n debug.pmcdump.ltr_ignore 2>/dev/null || echo "")
    if [ "$LTR_READ" != "524223" ]; then
      sysctl -w debug.pmcdump.ltr_ignore=524223 >/dev/null
    fi
  done

  LTR_AT_WAKE=$(sysctl -n debug.pmcdump.ltr_ignore)
  sleep 2
  LTR_AFTER_2S=$(sysctl -n debug.pmcdump.ltr_ignore)
  {
    echo "=== H2-LTR cycle $k (2027-01-01, AC power) ==="
    date '+%Y-%m-%d %H:%M:%S'
    echo "LTR_IGNORE at wake readback: $LTR_AT_WAKE; after 2s: $LTR_AFTER_2S"
    echo "Sleep count: $SC_BASE -> $SC_NOW"
    echo "Last sleep type: $(get_prop S0ixStandby 'Last sleep type')"
    echo "Last wake source: $(get_prop S0ixStandby 'Last wake source')"
    echo "Last SLP_S0 blockers at halt: $(get_prop S0ixStandby 'Last SLP_S0 blockers at halt')"
    echo "EC filter log: $(get_prop S0ixStandby 'EC filter log')"
    echo "Last residency us (SLP_S0 this sleep): $(get_prop S0ixStandby 'Last residency us')"
    echo "Total residency us: $RES_PRE -> $(get_prop S0ixStandby 'Total residency us')"
    echo "PMC SLP_S0 res 0x193C: $HW_PRE -> $(get_pmc_reg 0x193C)"
    echo "PMCDump slps0-dbg0: $(get_prop PMCDump slps0-dbg0)"
    echo "PMCDump slps0-dbg1: $(get_prop PMCDump slps0-dbg1)"
    echo "PMCDump slps0-dbg2: $(get_prop PMCDump slps0-dbg2)"
  } > "/tmp/h2-ltr-cycle${k}.txt"
done

sysctl -w debug.pmcdump.ltr_ignore=0 >/dev/null
echo "ALL_DONE（3 轮已完成，LTR_IGNORE=$(sysctl -n debug.pmcdump.ltr_ignore)）" > /tmp/h2-ltr-status.txt
