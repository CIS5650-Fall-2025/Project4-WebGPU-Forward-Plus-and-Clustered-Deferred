WebGL Forward+ and Clustered Deferred Shading
======================

**University of Pennsylvania, CIS 565: GPU Programming and Architecture, Project 4**

* Tianhong Zhou
* Tested on: (TODO) **Google Chrome 141.0.7390.54** on
  Windows 11, i9-13950HX @ 2.20GHz, 32GB RAM, NVIDIA GeForce RTX 4060 Laptop GPU 8GB (Personal Laptop)

### Live Demo

[Demo Link](https://tianhongzhou.github.io/Project4-WebGPU-Forward-Plus-and-Clustered-Deferred/)

### Screenshot

![](img/screenshot.png)

### Demo Video

<video
  src="img/video.mp4"
  controls
  playsinline
  muted
  preload="metadata"
  style="max-width:100%; height:auto;">
</video>

### Project Description

This project implements three real-time rendering paths - Naive, Forward+, and Clustered Deferred - on WebGPU, plus an extra-credit post-processing blur done entirely in a compute pass.

- Forward+:
  - Clustering compute shader: For each cluster, computed screen-space tile bounds and logarithmic depth slice, unprojected to view space, built an AABB, and intersected with each light's sphere.
  - Forward+ pipeline: Fragment shader calculates the cluster index from NDC and view-space depth using logarithmic slicing, then iterates only that cluster's lights to shade.

- Clustered Deferred:
  - G-buffer pass: MRT to three textures: position, normal, albedo. G-buffer FS only writes attributes.
  - Fullscreen lighting pass: Fullscreen triangle reads the G-buffer and the clustered light data and performs lighting per pixel. Used logarithmic z-slicing consistent with the cluster compute.

- Post-processing Blur (Compute)
  - Resources: Offscreen color, two ping-pong storage textures, and a filtering sampler.
  - Compute shader: Separable Gaussian blur with parameters in a small UBO. Two dispatches per frame (horizontal then vertical), each writing to a storage texture.
  - Persentation: A minimal blit render pass draws the blurred results to the canvas.

### Performance Analysis

![](img/fpsvsnumberoflight.png)

![](img/fpsvsMAXLIGHT.png)

From the plot, Clustered Deferred is faster at every light count and the gap widens as lights increase:

- 500 lights: Deferred - 240 FPS vs Forward+ - 240 FPS
- 2.5k lights: Deferred - 200 FPS vs Forward+ - 55 FPS
- 5k lights: Deferred - 120 FPS vs Forward+ - 25 FPS

Why is Deferred faster?

- Overdraw amortization. Forward+ shades in the geometry pass; any overdraw re-executes material sampling + light loop. Deferred writes attributes once to the G-buffer, then shades once per pixel in a fullscreen pass.
- Better cache/loop locality. One fullscreen pass doing tight light loops over clustered lists tends to be more coherent than many material/draw-bound forward passes.
- CPU/driver overhead. Lighting is decoupled from draw-call count; the heavy work is one pass vs. many.

Workload sweet spots

- Clustered Deferred excels when…
  - Light counts are high and/or scenes have significant overdraw.
  - Materials are simple/moderate and fit a compact G-buffer (pos/normal/albedo or a few params).
  - You want consistent performance regardless of material/draw complexity.
- Forward+ excels when…
  - You need transparency/MSAA handled natively (deferred transparency is awkward; MSAA G-buffers are expensive).
  - Memory bandwidth is tight (mobile/tile GPUs): deferred’s multiple MRTs (e.g., rgba16f position/normal) are bandwidth- and VRAM-heavy.
  - Materials are very diverse/complex and you don’t want to bloat the G-buffer with many parameters.

Benefits & Tradeoffs
- Clustered Deferred
  - Very scalable with many lights; overdraw cost minimized
  - One lighting pass; good coherence
- Forward+
  - Lower bandwidth; no G-buffer
  - Transparency/MSAA straightforward
  - Fewer render targets; simpler memory footprint

### New Effect Feature (Blur)

![](img/blur.png)

Overview
- What: A separable Gaussian blur implemented as two compute passes (horizontal then vertical), operating on an off-screen color buffer and ping-ponging between blurA/blurB storage textures. A tiny blit render pass then presents to the canvas.
- Why separable: Reduces complexity from O(W * H * R * R) (full 2D kernel) to O(W * H * R) by factoring the 2D Gaussian into two 1D passes.

Performance Impact
- Blur adds two compute dispatches plus a blit pass each frame. The compute passes are largely memory-bandwidth bound.
- Because blur is a pure post step, its cost is independent of light count; it stacks on top of the Deferred cost.

![](img/BLURfpsvsnumberoflight.png)

![](img/BLUR2fpsvsnumberoflight.png)

What I did to accelerate it
- Separable kernel (two 1D passes) to cut taps from O(R * R) -> O(R).
- RGBA8 storage for the post buffer and ping-pong targets (good bandwidth/compatibility for compute storage textures).
- Ping-pong write targets to avoid read/write hazards and to keep code simple and cache-friendly.

Optimizations beyond current implementation
- Half-resolution blur (classic for bloom): downsample to 1/2 or 1/4 res, blur there, then upsample/compose. This gives ~4×–16× fewer pixels with excellent perceived quality.
- Kawase / Dual-filter blur: iterative wide blur with very few samples per pass (offset pattern). Not perfectly Gaussian, but great quality/perf trade-off.

### Credits

- [Vite](https://vitejs.dev/)
- [loaders.gl](https://loaders.gl/)
- [dat.GUI](https://github.com/dataarts/dat.gui)
- [stats.js](https://github.com/mrdoob/stats.js)
- [wgpu-matrix](https://github.com/greggman/wgpu-matrix)
