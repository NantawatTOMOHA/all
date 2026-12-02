/*
 * pz_weather_noise.cl
 * Project Zomboid - WeatherPeriod Simplex noise GPU batch kernel
 *
 * Implements the standard Stefan Gustavson Simplex Noise (2012),
 * targeting PZ's SimplexNoise class (perm[512] short[], permMod12[512] short[]).
 * Grad3 table has 12 entries. permMod12 = perm % 12.
 */

#pragma OPENCL FP_CONTRACT OFF

typedef int   int32_t;
typedef uint  uint32_t;
typedef long  int64_t;
typedef ulong uint64_t;

// ── Grad3 table (12 entries × 3 components, matches PZ/Gustavson) ─────────
static constant float GRAD3[12][3] = {
    { 1, 1, 0}, {-1, 1, 0}, { 1,-1, 0}, {-1,-1, 0},
    { 1, 0, 1}, {-1, 0, 1}, { 1, 0,-1}, {-1, 0,-1},
    { 0, 1, 1}, { 0,-1, 1}, { 0, 1,-1}, { 0,-1,-1}
};

// ── Skew / unskew constants ───────────────────────────────────────────────
static constant double F2 = 0.3660254037844386;   // 0.5*(sqrt(3)-1)
static constant double G2 = 0.21132486540518713;  // (3-sqrt(3))/6
static constant double F3 = 1.0/3.0;
static constant double G3 = 1.0/6.0;

static int32_t fast_floor(double x) {
    int32_t xi = (int32_t)x;
    return (x < (double)xi) ? xi - 1 : xi;
}

// ── 2-D Simplex noise ─────────────────────────────────────────────────────
// perm and permMod12 are ushort[512] (Java short[] cast to unsigned)
static double simplex2d(global const ushort* perm,
                        global const ushort* permMod12,
                        double xin, double yin)
{
    // Skew input space
    double s  = (xin + yin) * F2;
    int32_t i = fast_floor(xin + s);
    int32_t j = fast_floor(yin + s);
    double  t = (double)(i + j) * G2;

    double X0 = (double)i - t;
    double Y0 = (double)j - t;
    double x0 = xin - X0;
    double y0 = yin - Y0;

    // Determine simplex (triangle) corner offsets
    int32_t i1, j1;
    if (x0 > y0) { i1 = 1; j1 = 0; }
    else          { i1 = 0; j1 = 1; }

    double x1 = x0 - (double)i1 + G2;
    double y1 = y0 - (double)j1 + G2;
    double x2 = x0 - 1.0 + 2.0*G2;
    double y2 = y0 - 1.0 + 2.0*G2;

    // Hashed gradient indices
    uint32_t ii = (uint32_t)i & 255u;
    uint32_t jj = (uint32_t)j & 255u;
    uint32_t gi0 = permMod12[(ii      + (uint32_t)perm[jj     & 0x1FFu]) & 0x1FFu];
    uint32_t gi1 = permMod12[(ii + i1 + (uint32_t)perm[(jj + j1) & 0x1FFu]) & 0x1FFu];
    uint32_t gi2 = permMod12[(ii + 1  + (uint32_t)perm[(jj + 1 ) & 0x1FFu]) & 0x1FFu];

    // Contributions from three corners
    double n0 = 0.0, n1 = 0.0, n2 = 0.0;

    double t0 = 0.5 - x0*x0 - y0*y0;
    if (t0 >= 0.0) {
        t0 *= t0;
        n0  = t0 * t0 * ((double)GRAD3[gi0][0]*x0 + (double)GRAD3[gi0][1]*y0);
    }
    double t1 = 0.5 - x1*x1 - y1*y1;
    if (t1 >= 0.0) {
        t1 *= t1;
        n1  = t1 * t1 * ((double)GRAD3[gi1][0]*x1 + (double)GRAD3[gi1][1]*y1);
    }
    double t2 = 0.5 - x2*x2 - y2*y2;
    if (t2 >= 0.0) {
        t2 *= t2;
        n2  = t2 * t2 * ((double)GRAD3[gi2][0]*x2 + (double)GRAD3[gi2][1]*y2);
    }

    return 70.0 * (n0 + n1 + n2);
}

// ── 3-D Simplex noise ─────────────────────────────────────────────────────
static double simplex3d(global const ushort* perm,
                        global const ushort* permMod12,
                        double xin, double yin, double zin)
{
    double s  = (xin + yin + zin) * F3;
    int32_t i = fast_floor(xin + s);
    int32_t j = fast_floor(yin + s);
    int32_t k = fast_floor(zin + s);
    double  t = (double)(i + j + k) * G3;

    double X0 = (double)i - t, Y0 = (double)j - t, Z0 = (double)k - t;
    double x0 = xin - X0, y0 = yin - Y0, z0 = zin - Z0;

    int32_t i1,j1,k1,i2,j2,k2;
    if      (x0>=y0 && y0>=z0) { i1=1;j1=0;k1=0; i2=1;j2=1;k2=0; }
    else if (x0>=y0 && x0>=z0) { i1=1;j1=0;k1=0; i2=1;j2=0;k2=1; }
    else if (x0>=z0)            { i1=0;j1=1;k1=0; i2=1;j2=1;k2=0; }
    else if (y0>=z0)            { i1=0;j1=1;k1=0; i2=0;j2=1;k2=1; }
    else if (y0>=x0)            { i1=0;j1=0;k1=1; i2=0;j2=1;k2=1; }
    else                        { i1=0;j1=0;k1=1; i2=1;j2=0;k2=1; }

    double x1=x0-(double)i1+G3, y1=y0-(double)j1+G3, z1=z0-(double)k1+G3;
    double x2=x0-(double)i2+2.0*G3, y2=y0-(double)j2+2.0*G3, z2=z0-(double)k2+2.0*G3;
    double x3=x0-1.0+3.0*G3, y3=y0-1.0+3.0*G3, z3=z0-1.0+3.0*G3;

    uint32_t ii=(uint32_t)i&255u, jj=(uint32_t)j&255u, kk=(uint32_t)k&255u;
    uint32_t gi0=permMod12[(ii   +perm[(jj   +perm[kk    & 0x1FFu]) & 0x1FFu]) & 0x1FFu];
    uint32_t gi1=permMod12[(ii+i1+perm[(jj+j1+perm[(kk+k1) & 0x1FFu]) & 0x1FFu]) & 0x1FFu];
    uint32_t gi2=permMod12[(ii+i2+perm[(jj+j2+perm[(kk+k2) & 0x1FFu]) & 0x1FFu]) & 0x1FFu];
    uint32_t gi3=permMod12[(ii+1 +perm[(jj+1 +perm[(kk+1 ) & 0x1FFu]) & 0x1FFu]) & 0x1FFu];

    double n0=0.0,n1=0.0,n2=0.0,n3=0.0;
    double t0=0.6-x0*x0-y0*y0-z0*z0;
    if(t0>=0.0){t0*=t0;n0=t0*t0*(GRAD3[gi0][0]*x0+GRAD3[gi0][1]*y0+GRAD3[gi0][2]*z0);}
    double tt1=0.6-x1*x1-y1*y1-z1*z1;
    if(tt1>=0.0){tt1*=tt1;n1=tt1*tt1*(GRAD3[gi1][0]*x1+GRAD3[gi1][1]*y1+GRAD3[gi1][2]*z1);}
    double tt2=0.6-x2*x2-y2*y2-z2*z2;
    if(tt2>=0.0){tt2*=tt2;n2=tt2*tt2*(GRAD3[gi2][0]*x2+GRAD3[gi2][1]*y2+GRAD3[gi2][2]*z2);}
    double tt3=0.6-x3*x3-y3*y3-z3*z3;
    if(tt3>=0.0){tt3*=tt3;n3=tt3*tt3*(GRAD3[gi3][0]*x3+GRAD3[gi3][1]*y3+GRAD3[gi3][2]*z3);}

    return 32.0*(n0+n1+n2+n3);
}

// ────────────────────────────────────────────────────────────────────────────
// Kernel: batch 2-D noise
//
// Dispatched as 1-D NDRange of size `count`.
// queries[i*2+0] = x,  queries[i*2+1] = y
// results[i]     = noise(x, y)
// ────────────────────────────────────────────────────────────────────────────
kernel void weather_noise_batch_2d(
    global const ushort* perm,
    global const ushort* permMod12,
    global const double* queries,   // [count * 2]
    global       float*  results,   // [count]
    const  int    count)
{
    int id = get_global_id(0);
    if (id >= count) return;

    double x = queries[(long)id * 2 + 0];
    double y = queries[(long)id * 2 + 1];
    results[id] = (float)simplex2d(perm, permMod12, x, y);
}

// ────────────────────────────────────────────────────────────────────────────
// Kernel: batch 3-D noise
// queries[i*3+0..2] = x, y, z
// ────────────────────────────────────────────────────────────────────────────
kernel void weather_noise_batch_3d(
    global const ushort* perm,
    global const ushort* permMod12,
    global const double* queries,   // [count * 3]
    global       float*  results,   // [count]
    const  int    count)
{
    int id = get_global_id(0);
    if (id >= count) return;

    double x = queries[(long)id * 3 + 0];
    double y = queries[(long)id * 3 + 1];
    double z = queries[(long)id * 3 + 2];
    results[id] = (float)simplex3d(perm, permMod12, x, y, z);
}

// ────────────────────────────────────────────────────────────────────────────
// Kernel: WeatherPeriod time-series noise
//
// Pre-computes weatherNoise for a range of world-time steps.
// One work item per time step.
//
// timeStart + step * i = the world time for step i
// noiseX = fixed X coordinate used by WeatherPeriod (passed in)
// ────────────────────────────────────────────────────────────────────────────
kernel void weather_period_timeseries(
    global const ushort* perm,
    global const ushort* permMod12,
    global       float*  results,    // [steps]
    const  double timeStart,
    const  double timeStep,
    const  double noiseX,
    const  int    steps)
{
    int id = get_global_id(0);
    if (id >= steps) return;

    double t = timeStart + (double)id * timeStep;
    results[id] = (float)simplex2d(perm, permMod12, noiseX, t);
}
