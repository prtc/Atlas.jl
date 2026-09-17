"""Reference values for Atlas.jl task T3 (Abundances), produced during the porch audit of
~/calc_stars/xyz/ on 2026-09-17 (Paula + Claude Fable 5.1). Independent of xyz.R / nxnynz.pro:
solves the (X,Y,Z) -> (nx,ny,nz) problem as one 3x3 linear system instead of Yong's A..I terms.

Semantics, verified against atlas12.for READIN (lines ~1960-2000) and the XABUND block (~2223-2228):
  ABUNDANCE SCALE s          -> xrelative(Z>=3) = log10(s)
  ABUNDANCE CHANGE 1 nx, 2 ny -> number fractions of all nuclei (used as-is, XABUND(J,1)=ABUND(1))
  ABUNDANCE CHANGE Z v (Z>=3) -> v = log10(N_Z / N_total), solar-before-scaling
  XABUND(J,Z) = 10**(v + xrelative)  -- NOT renormalized; nx+ny+sum(XABUND) is whatever the card says
  A(X) = v + 12 - log10(nx)  (the "0.04 dex" offset is log10(0.92068) = -0.0359)
  [Fe/H] = log10(s*10^v_Fe/nx) - log10(10^v_Fe,sun/nx_sun)
"""
import re, glob, os, csv, numpy as np
X="/home/pcoelho/calc_stars/xyz/"
aw={int(p[0]):float(p[3]) for l in open(X+"atomic_weights.txt") for p in [l.split()] if len(p)>=4 and p[0].isdigit()}
def read_card(path):
    nums=[float(t) for t in re.findall(r"-?\d+\.?\d*", open(path).read())]
    d={int(nums[i]):nums[i+1] for i in range(1,len(nums),2)}
    return nums[0],d
mx,my=aw[1],aw[2]
s0,sun=read_card(X+"abundances_a+09.txt"); nx_s,ny_s=sun[1],sun[2]
met={z:10**v for z,v in sun.items() if z>=3}; nz_s=sum(met.values()); mz=sum(met[z]*aw[z] for z in met)/nz_s
def fractions_from_YZ(Y,Z):
    A=np.array([[Y*mx,Y*my-my,Y*mz],[Z*mx,Z*my,Z*mz-mz],[1,1,1]]); return np.linalg.solve(A,[0,0,1.0])
def fractions_from_Y_feh(Y,feh):
    k=10**feh*nz_s/nx_s   # nz/nx fixed by [Fe/H] (scaled-solar metals)
    A=np.array([[Y*mx,Y*my-my,Y*mz],[-k,0,1],[1,1,1]]); return np.linalg.solve(A,[0,0,1.0])
def feh_of(nx,scale): return np.log10(scale*10**sun[26]/nx)-np.log10(10**sun[26]/nx_s)
rows=[]
for f in sorted(glob.glob(X+"abund_feh*.txt")):
    sc,d=read_card(f); nx,ny=d[1],d[2]; nz=sc*sum(10**v for z,v in d.items() if z>=3)
    M=nx*mx+ny*my+nz*mz; Y=ny*my/M
    name=os.path.basename(f); m=re.match(r"abund_feh([+-]\d\.\d\d)(Y(\d\.\d\d))?",name)
    feh_t=float(m.group(1)); Y_t=float(m.group(3)) if m.group(3) else None
    # the base card of this [Fe/H] node (what the He- and element-varied cards should agree with in [Fe/H])
    scb,db=read_card(X+f"abund_feh{m.group(1)}.txt"); feh_base=feh_of(db[1],scb)
    rows.append(dict(file=name, scale=sc, nx=nx, ny=ny, sum_fractions=nx+ny+nz, feh=feh_of(nx,sc), Y=Y, Z=nz*mz/M,
        feh_label=feh_t, Y_label=(Y_t if Y_t else 0.2485), feh_base=feh_base, dfeh_vs_base=feh_of(nx,sc)-feh_base))
with open("reference_abundance_cards.csv","w",newline="") as fh:
    fh.write("# reference for Atlas.jl T3; generated 2026-09-17 by reference_abundances.py from ~/calc_stars/xyz/abund_feh*.txt\n")
    fh.write(f"# solar card abundances_a+09.txt: nx={nx_s} ny={ny_s} nz={nz_s:.7f} mz={mz:.5f} mx={mx} my={my}; atomic weights atomic_weights.txt (NIST 2022-08-25)\n")
    w=csv.DictWriter(fh,fieldnames=list(rows[0].keys())); w.writeheader()
    for r in rows: w.writerow({k:(f"{v:.6f}" if isinstance(v,float) else v) for k,v in r.items()})
print(open("reference_abundance_cards.csv").read())
