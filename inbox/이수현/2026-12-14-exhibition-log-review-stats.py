#!/usr/bin/env python3
# 전시 판정 CSV 일별 요약 (읽기 전용) — inbox/이수현/2026-12-14-exhibition-log-review.md 의 표를 만든 스크립트
# 사용: python3 -I 2026-12-14-exhibition-log-review-stats.py <csv>...
import csv, sys, collections, datetime as dt, statistics

KST = dt.timezone(dt.timedelta(hours=9))
def ts(ms): return dt.datetime.fromtimestamp(ms / 1000, KST).strftime("%m-%d %H:%M:%S")

def danger_releases(rows, w, t):
    """locked_danger → unlocked 해제마다 불변식 ⑨를 Core 규칙(policy.cpp 7단계)대로 본다.
    hazard > mid(high · warning · danger · fault)가 나오면 확인 버튼과 안전 시계가 지워지므로,
    해제 직전의 마지막 hazard > mid 행 뒤로 (1) 안전 시간 (2) ACK_ALERT (3) 해제 행 presence를 잰다.
    안전 시간은 Core 단조 시계 t_ms로 잰다. CSV t_ms = Policy in.now_ms = mono_ms()(main.cpp 193 · 249행)라
    P_lock_release_s를 세는 시계와 같다. 벽시계 wall_ms는 시각 표시에만 쓴다(#286 재범 리뷰).
    CSV가 잠긴 채 시작해 해제 앞에 hazard > mid 행이 없으면 안전 시계 시작을 이 파일로 알 수 없어
    그 해제는 건너뛰고 skipped에 시각만 남긴다."""
    out, skipped = [], []
    for i in range(1, len(rows)):
        if rows[i - 1]["lock"] != "locked_danger" or rows[i]["lock"] != "unlocked":
            continue
        j = max((k for k in range(i) if rows[k]["hazard"] not in ("low", "mid")), default=None)
        if j is None:
            skipped.append(ts(w[i]))
            continue
        safe_s = (t[i] - t[j + 1]) / 1000
        ack = any("ACK_ALERT" in rows[k]["commands"] for k in range(j + 1, i + 1))
        out.append((ts(w[i]), round(safe_s, 1), ack, rows[i]["presence"]))
    return out, skipped

for path in sys.argv[1:]:
    rows = list(csv.DictReader(open(path)))
    rows = [r for r in rows if r["wall_ms"] and float(r["wall_ms"]) > 0]
    w = [float(r["wall_ms"]) for r in rows]
    t = [float(r["t_ms"]) for r in rows]
    print(f"\n######## {path.split('/')[-1]}  rows={len(rows)}  {ts(w[0])} ~ {ts(w[-1])}  {(w[-1]-w[0])/3600000:.2f} h")
    gaps = [(t[i] - t[i-1], i) for i in range(1, len(t))]
    big = [(d, i) for d, i in gaps if d > 2000]
    print(f"gap>2s {len(big)}  max_gap_ms {max(d for d,_ in gaps):.0f}" + "".join(f"\n  gap {d:.0f} ms at {ts(w[i])}" for d, i in big[:5]))
    late = sorted(float(r["late_ms"] or 0) for r in rows)
    print(f"late_ms p99 {late[int(len(late)*0.99)]:.0f} max {late[-1]:.0f}  work_us max {max(int(r['work_us'] or 0) for r in rows)}  rx_dropped max {max(int(r['rx_dropped'] or 0) for r in rows)}")
    # 행마다 다음 행까지의 시간(초)을 그 상태의 지속시간으로
    dur = [(t[i+1] - t[i]) / 1000 if i + 1 < len(t) else 0.5 for i in range(len(t))]
    def tally(col):
        c = collections.Counter()
        for r, d in zip(rows, dur): c[r[col]] += d
        return {k: round(v / 60, 1) for k, v in c.most_common()}
    for col in ("hazard", "lock", "presence", "fan_level"):
        print(f"{col} 분: {tally(col)}")
    # 상태 진입 횟수와 지속
    for col in ("lock", "hazard", "alert"):
        ent = collections.Counter(); spans = collections.defaultdict(list); prev = None; start = 0
        for i, r in enumerate(rows):
            v = r[col]
            if v != prev:
                if prev is not None: spans[prev].append((w[i] - start) / 1000)
                ent[v] += 1; prev = v; start = w[i]
        spans[prev].append((w[-1] - start) / 1000)
        print(f"{col} 진입: " + ", ".join(f"{k} {ent[k]}회(중앙 {statistics.median(spans[k]):.0f}s, 최대 {max(spans[k]):.0f}s)" for k in ent if k not in ("unlocked", "low", "NONE", "")))
    vf0 = sum(d for r, d in zip(rows, dur) if r["vision_fresh"] in ("0", "false"))
    print(f"vision_fresh=0 {vf0:.0f}s  fan_ack=0 {sum(1 for r in rows[20:] if r['fan_ack']=='0')}행  ind_ack=0 {sum(1 for r in rows[20:] if r['ind_ack']=='0')}행  pm_saturated {sum(1 for r in rows if r['pm_saturated']=='1')}행")
    rs = collections.Counter()
    for r in rows:
        for x in filter(None, r["reasons"].split("|")): rs[x] += 1
    print("reasons(행): " + ", ".join(f"{k} {v}" for k, v in rs.most_common(10)))
    rel, skipped = danger_releases(rows, w, t)
    if skipped:
        print(f"위험 잠금 해제 건너뜀 {len(skipped)}건(잠긴 채 시작해 안전 시계 시작을 알 수 없음): {', '.join(skipped)}")
    if rel:
        bad = [x for x in rel if x[1] < 10 or not x[2] or x[3] != "present"]
        print(f"위험 잠금 해제 {len(rel)}건: 안전 시간 최소 {min(x[1] for x in rel)} s, ACK 뒤 해제 {sum(x[2] for x in rel)}, present {sum(x[3] == 'present' for x in rel)}, 어긋남 {len(bad)}" + "".join(f"\n  어긋남 {x}" for x in bad))
    # 음성 명령
    v = [r for r in rows if r["voice_intent"]]
    vc = collections.Counter((r["voice_intent"], r["voice_accepted"], r["voice_reason"]) for r in v)
    print(f"voice 행 {len(v)}: " + ", ".join(f"{k[0]}/{'수락' if k[1] in ('1','true') else '거절'}{'/'+k[2] if k[2] else ''} {n}" for k, n in vc.most_common(20)))
    cm = collections.Counter(x for r in rows for x in filter(None, r["commands"].split("|")))
    print("commands: " + ", ".join(f"{k} {n}" for k, n in cm.most_common(15)))
    print(f"t_max 최대 {max(float(r['t_max'] or 0) for r in rows):.1f} °C  pm25 최대 {max(float(r['pm25'] or 0) for r in rows):.1f}")
