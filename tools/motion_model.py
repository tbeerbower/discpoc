#!/usr/bin/env python3
"""Sample-by-sample model of the watch's MotionDetector (discpoc/source/MotionDetector.mc),
with the same rules and constants (gyroscope watches only). Change both together.

Runs the detector over the raw accelerometer and gyroscope data in activity files and
lists the throws and gestures it would have reported. The hole each sample belongs to
comes from the file's own `hole` record field, so the first-throw rule applies as on
the watch.

Usage: python3 tools/motion_model.py round.fit ...      (needs: pip install fitdecode)
"""
import sys
HZ=100
# constants (mirror MotionDetector.mc)
THROW_G=2.0; THROW_MIN_MS=230; CAND_MIN_MS=150; FH_SPIN_DPS=850; FH_PEAK_G=9.0; THROW_PEAK_G=3.5; THROW_SPIN_DPS=400; SPIN_WINDOW_MS=500
IMPACT_G=3.0; IMPACT_PEAK_G=5.0; IMPACT_MAX_MS=120; TAP_GAP_MIN_MS=150; TAP_GAP_MAX_MS=600
AXIS_G=4.0; HIP_PAIR=True; HIP_PAIR_MAX_MS=1000; HIP_X_MG=1500; HIP_Z_MG=5000; GESTURE_GUARD_MS=1000; FIRST_THROW_MS=400; FIRST_WINDOW_MS=800; RELEASE_MS=1800; THROW_LOCK_MS=2500
class Detector:
    def __init__(s,on):
        s.on=on; s.n=0; s.lastFh=-10**9; s.throws_on_hole=0; s.acc=0; s.mute_until=-1
        s.hi_start=-1; s.lastSpin=-10**9
        s.cand=None  # dict(start,end,peak,spin,deadline)
        s.pending=[] # confirmed-shape throws waiting for gesture guard: (start, peak mg)
        s.lastThrow=-10**9
        s.imp_start=-1; s.imp_peak=0; s.imp_axes=None
        s.taps=[]   # (ms, ax,ay,az)
        s.lastGesture=None
    def feed(s,t,ax,ay,az,gx,gy,gz):  # ms, mg, dps
        dt=t-s.prev_t if getattr(s,'prev_t',None) is not None else 1000//HZ; s.prev_t=t
        m2=ax*ax+ay*ay+az*az; g2=gx*gx+gy*gy+gz*gz
        if t<s.mute_until:
            s.hi_start=-1; s.imp_start=-1; return
        if g2>=THROW_SPIN_DPS**2: s.lastSpin=t
        if gy<=-FH_SPIN_DPS: s.lastFh=t
        # --- impacts (short sharp hits) ---
        if m2>=(IMPACT_G*1000)**2:
            if s.imp_start<0: s.imp_start=t; s.imp_peak=0
            if m2>s.imp_peak: s.imp_peak=m2; s.imp_axes=(ax,ay,az)
        elif s.imp_start>=0:
            w=t-s.imp_start; s.imp_start=-1
            if w<=IMPACT_MAX_MS and s.imp_peak>=(IMPACT_PEAK_G*1000)**2: s.tap(t,s.imp_axes)
        # --- throw shape: >2 g for 150 ms, 3.5 g peak and 400 dps spin nearby ---
        if m2>=(THROW_G*1000)**2:
            if s.hi_start<0: s.hi_start=t; s.runpk=0; s.acc=0
            s.acc+=dt
            if m2>s.runpk: s.runpk=m2
        else:
            if s.hi_start>=0 and t-s.hi_start>=CAND_MIN_MS and s.cand is None:
                s.cand=dict(start=s.hi_start,deadline=max(t+SPIN_WINDOW_MS,s.hi_start+FIRST_WINDOW_MS),acc=s.acc,run=t-s.hi_start,peak=s.runpk,spin=s.lastSpin>=s.hi_start-SPIN_WINDOW_MS,fh=s.lastFh>=s.hi_start-SPIN_WINDOW_MS)
            s.hi_start=-1
        c=s.cand
        if c is not None:
            if m2>c['peak']: c['peak']=m2
            if t-s.lastSpin==0: c['spin']=True
            if t-s.lastFh==0: c['fh']=True
            if t<c['start']+FIRST_WINDOW_MS and m2>=(THROW_G*1000)**2: c['acc']+=dt
            if t>=c['deadline']:
                s.cand=None
                near=s.lastGesture is not None and s.lastGesture[0]-GESTURE_GUARD_MS<=c['start']<=s.lastGesture[1]+GESTURE_GUARD_MS
                normal=c['run']>=THROW_MIN_MS and c['spin'] and c['peak']>=(THROW_PEAK_G*1000)**2 and (s.throws_on_hole>0 or c['acc']>=FIRST_THROW_MS)
                # a forehand is short but extreme: 9 g while turning hard the forehand way (-y)
                forehand=c['fh'] and c['peak']>=(FH_PEAK_G*1000)**2
                if (normal or forehand) and not near: s.pending.append((c['start'],int(c['peak']**0.5)))
        # --- release throws once the gesture guard has passed ---
        while s.pending and t>=s.pending[0][0]+RELEASE_MS:
            st,pk=s.pending.pop(0)
            if st-s.lastThrow>=THROW_LOCK_MS:
                s.lastThrow=st; s.throws_on_hole+=1; s.on('throw',st,pk)
    def tap(s,t,axes):
        s.taps=[x for x in s.taps if t-x[0]<=TAP_GAP_MAX_MS*2]
        if s.taps and t-s.taps[-1][0]<TAP_GAP_MIN_MS: return
        s.taps.append((t,)+axes)
        # Hip slaps: two in a row are enough. At 50 Hz a 10-20 ms slap often
        # falls between samples, so the third may never be seen.
        if HIP_PAIR and len(s.taps)>=2:
            a,b=s.taps[-2:]
            hip=lambda x: x[1]<=-HIP_X_MG and x[3]<=-HIP_Z_MG and x[2]<AXIS_G*1000
            if TAP_GAP_MIN_MS<=b[0]-a[0]<=HIP_PAIR_MAX_MS and hip(a) and hip(b):
                s.gesture(a[0],b[0],'basket'); return
        if len(s.taps)>=3:
            a,b,c=s.taps[-3:]
            if TAP_GAP_MIN_MS<=b[0]-a[0]<=TAP_GAP_MAX_MS and TAP_GAP_MIN_MS<=c[0]-b[0]<=TAP_GAP_MAX_MS:
                mx=(a[1]+b[1]+c[1])/3; my=(a[2]+b[2]+c[2])/3; mz=(a[3]+b[3]+c[3])/3
                kind='mark' if my>=AXIS_G*1000 else ('basket' if mx<=-HIP_X_MG and mz<=-AXIS_G*1000 else None)
                s.gesture(a[0],c[0],kind)
    def gesture(s,t0,t1,kind):
        s.taps=[]; s.lastGesture=(t0,t1)
        # a gesture cancels throw shapes found around it (hip slaps look like throws)
        s.pending=[p for p in s.pending if not (t0-GESTURE_GUARD_MS<=p[0]<=t1+GESTURE_GUARD_MS)]
        if s.cand and t0-GESTURE_GUARD_MS<=s.cand['start']: s.cand=None
        if kind: s.on(kind,t0)


# What the round does with the detector's reports (mirror Spike.mc): the first fist
# bump within CONFIRM_MS of a detected throw (CONFIRM_HARD_MS after a hard one)
# confirms it, any other bump adds a throw; a basket ends the hole.
CONFIRM_MS=20000; CONFIRM_HARD_MS=30000; HARD_THROW_MG=9000
def score(ev):
    holes=[[]]; last=None; window=0
    for e in ev:
        kind,x=e[0],e[1]
        if kind=='throw':
            holes[-1].append('T'); last=x; window=(CONFIRM_HARD_MS if e[2]>=HARD_THROW_MG else CONFIRM_MS)/1000
        elif kind=='mark':
            if last is not None and x-last<=window: holes[-1][-1]='T+'; last=None
            else: holes[-1].append('M')
        elif kind=='basket' and holes[-1]:
            holes.append([]); last=None
    return [h for h in holes if h]

def run(path):
    import datetime as dt, fitdecode
    A=[];G=[];holes=[]
    with fitdecode.FitReader(path) as fr:
        for f in fr:
            if not isinstance(f, fitdecode.FitDataMessage): continue
            d={fd.name:fd.value for fd in f.fields}
            if f.name in ('accelerometer_data','gyroscope_data'):
                t0=d['timestamp'].timestamp()+d.get('timestamp_ms',0)/1000
                k='calibrated_accel_' if f.name[0]=='a' else 'calibrated_gyro_'
                rows=[(t0+o/1000,d[k+'x'][i],d[k+'y'][i],d[k+'z'][i]) for i,o in enumerate(d['sample_time_offset'])]
                (A if f.name[0]=='a' else G).extend(rows)
            elif f.name=='record' and d.get('hole') is not None:
                if not holes or holes[-1][1]!=d['hole']: holes.append((d['timestamp'].timestamp(),d['hole']))
    ev=[]; base=A[0][0]
    det=Detector(lambda kind,ms,pk=0: ev.append((kind,base+ms/1000,pk)))
    h=0
    for i,(t,x,y,z) in enumerate(A):
        while h<len(holes) and t>=holes[h][0]:
            det.throws_on_hole=0; h+=1
        g=G[i][1:] if i<len(G) else (0,0,0)
        det.feed(int((t-base)*1000),round(x),round(y),round(z),*g)
    hm=lambda x: dt.datetime.fromtimestamp(x,dt.timezone.utc).strftime('%H:%M:%S')
    print(path, {k:sum(1 for e in ev if e[0]==k) for k in ('throw','mark','basket')})
    for k,x,pk in ev: print(' ',hm(x),'UTC',k,f'{pk/1000:.1f} g' if k=='throw' else '')
    holes=score(ev)
    print('  shots per hole (T throw, T+ throw confirmed by a bump, M added by a bump):')
    for i,h in enumerate(holes): print(f'    hole {i+1}: {len(h)}  ',' '.join(h))
    print('  total',sum(len(h) for h in holes))

if __name__=='__main__':
    for p in sys.argv[1:]: run(p)
