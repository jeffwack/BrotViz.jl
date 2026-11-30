"""
    parameterray(θ::Rational; depth = 30, sharpness = 8, R = 2.0^16, maxnewton = 64)

Trace the parameter ray of the Mandelbrot set at external angle `θ` (in turns),
returning its points from the outside inward.

The parameter ray at angle θ is the set of ``c`` with ``Φ_M(c) = r e^{2πiθ}``,
``r > 1``. Since ``Φ_M(c) = Φ_c(c)`` and ``Φ_c(f_c^{∘k}(z)) = Φ_c(z)^{2^k}``, a
point of the ray solves ``f_c^{∘k}(c) ≈ (r e^{2πiθ})^{2^k}`` once that value is
large. As in dynamic ray tracing, the angle is doubled exactly at each of the
`depth` levels while the radius is square-rooted, over `sharpness` points per
level; each point is found by Newton's method in ``c``, starting from the
previous one.

Rays at preperiodic angles land at Misiurewicz points, which they approach
quickly. Rays at periodic angles land at the parabolic root of a hyperbolic
component, which they approach only like `1/depth`.
"""
function parameterray(θ::Rational; depth::Int = 30, sharpness::Int = 8,
        R::Real = 2.0^16, maxnewton::Int = 64)
    ray, unconverged = _parameterray(θ, depth, sharpness, R, maxnewton)
    unconverged > 0 && @warn "Newton did not converge at $unconverged of $(length(ray)) ray points." θ depth
    return ray
end

# The ray and the number of its points at which Newton's method did not converge.
# The ray stops early once c is too close to M for Float64: f_c^{∘k}(c) then
# overflows and the ray cannot move any further.
function _parameterray(θ::Rational, depth::Int, sharpness::Int, R::Real, maxnewton::Int)
    ray = ComplexF64[]
    angle = mod(θ, 1)
    c = R * cispi(2 * Float64(angle))
    unconverged = 0
    for k in 0:(depth - 1)
        k > 0 && (angle = mod(2angle, 1))
        direction = cispi(2 * Float64(angle))
        for j in 0:(sharpness - 1)
            target = R^(0.5^((j + 0.5) / sharpness)) * direction
            c, status = _raynewton(c, target, k, maxnewton)
            status === :overflow && return ray, unconverged
            status === :converged || (unconverged += 1)
            push!(ray, c)
        end
    end
    return ray, unconverged
end

# Solve f_c^{∘(k+1)}(0) = f_c^{∘k}(c) = target for c by Newton's method from c.
# Returns the new c and :converged, :overflow (the Newton step is not finite), or
# :maxiter.
function _raynewton(c::ComplexF64, target::ComplexF64, k::Int, maxnewton::Int)
    for _ in 1:maxnewton
        z = zero(c)
        dz = zero(c)
        for _ in 0:k
            dz = 2z * dz + 1
            z = z * z + c
        end
        cnew = c - (z - target) / dz
        isfinite(cnew) || return c, :overflow
        if abs(cnew - c) <= 8eps(abs(cnew)) || abs(z - target) <= 64eps(abs(target))
            return cnew, :converged
        end
        c = cnew
    end
    return c, :maxiter
end

"""
    parameterrayfan(θ0, θ1; box, spacing = (box[2] - box[1]) / 300, depth = 30, maxlevel = 16)

Sample the parameter rays at angles between `θ0` and `θ1` densely enough that,
within `box = (xmin, xmax, ymin, ymax)`, neighbouring rays are at most `spacing`
apart. Returns the sorted angles and their rays.

Starting from the rays at `θ0` and `θ1`, an interval of angles is bisected
whenever its two rays are more than `spacing` apart at some common potential
inside the box (the points of rays from [`parameterray`](@ref) with the same
`depth` correspond to equal potentials). Bisection stops after `maxlevel`
levels, which bounds the denominators at `2^maxlevel` times those of the ends.
"""
function parameterrayfan(θ0::Rational, θ1::Rational; box,
        spacing::Real = (box[2] - box[1]) / 300, depth::Int = 30, maxlevel::Int = 16)
    xmin, xmax, ymin, ymax = box
    inbox(p) = xmin <= real(p) <= xmax && ymin <= imag(p) <= ymax
    # rays that reach Float64's limit stop early, so compare only common points
    gap(a, b) = maximum((abs(a[i] - b[i]) for i in 1:min(length(a), length(b))
        if inbox(a[i]) || inbox(b[i])); init = 0.0)
    nwarn = Ref(0)
    function trace(θ)
        ray, unconverged = _parameterray(θ, depth, 8, 2.0^16, 64)
        unconverged > 0 && (nwarn[] += 1)
        return ray
    end
    angles = [θ0]
    rays = [trace(θ0)]
    function subdivide(θa, ra, θb, rb, level)
        (level < maxlevel && gap(ra, rb) > spacing) || return
        θm = (θa + θb) / 2
        rm = trace(θm)
        subdivide(θa, ra, θm, rm, level + 1)
        push!(angles, θm)
        push!(rays, rm)
        subdivide(θm, rm, θb, rb, level + 1)
    end
    last = trace(θ1)
    subdivide(θ0, rays[1], θ1, last, 0)
    push!(angles, θ1)
    push!(rays, last)
    nwarn[] > 0 && @warn "Newton did not converge at some points of $(nwarn[]) of $(length(rays)) rays." depth
    return angles, rays
end

"""
    parameterrayfanplot!(ax, θ0, θ1; box, spacing, depth = 30, maxlevel = 16,
                         colormap = :viridis, colorby = :angle, alpha = 1.0, linewidth = 2.0)

Plot the parameter rays at all angles between `θ0` and `θ1`, sampled by
[`parameterrayfan`](@ref) so that they are no more than `spacing` apart inside
`box = (xmin, xmax, ymin, ymax)`, into an existing `Axis` limited to `box`.
The rays are drawn by [`rayfanplot!`](@ref), which describes the coloring keywords.
"""
function parameterrayfanplot!(ax, θ0::Rational, θ1::Rational; box,
        spacing::Real = (box[2] - box[1]) / 300, depth::Int = 30, maxlevel::Int = 16,
        kwargs...)
    angles, rays = parameterrayfan(θ0, θ1; box, spacing, depth, maxlevel)
    rayfanplot!(ax, angles, rays; kwargs...)
    limits!(ax, box...)
    return ax
end

"""
    rayfanplot!(ax, angles, rays; colormap = :viridis, colorby = :angle, alpha = 1.0,
                linewidth = 2.0)

Draw `rays` (vectors of complex points), each colored according to its angle in
`angles`, into an existing `Axis`. The rays can be anything indexed by angle, for
example the output of [`parameterrayfan`](@ref), or radial segments
`[cispi(2θ), r * cispi(2θ)]` to show the same angles on the unit circle.

With `colorby = :angle` each ray is colored by its angle; with `colorby = :random`
each ray gets a pseudorandom color from `colormap`, derived from a hash of its
angle, so that the same angle gets the same color in every plot. `alpha` sets the
opacity of the rays.
"""
function rayfanplot!(ax, angles, rays; colormap = :viridis, colorby::Symbol = :angle,
        alpha::Real = 1.0, linewidth = 2.0)
    if colorby == :angle
        value = θ -> Float64(θ)
        colorrange = Float64.(extrema(angles))
    elseif colorby == :random
        value = θ -> hash(θ) / typemax(UInt)
        colorrange = (0.0, 1.0)
    else
        error("Unknown colorby: $colorby (expected :angle or :random)")
    end
    # One lines! call for all rays, separated by NaN, is far faster than one per ray.
    xs, ys, colors = Float64[], Float64[], Float64[]
    for (θ, ray) in zip(angles, rays)
        append!(xs, real.(ray), NaN)
        append!(ys, imag.(ray), NaN)
        append!(colors, fill(value(θ), length(ray) + 1))
    end
    lines!(ax, xs, ys; color = colors, colormap, colorrange, alpha, linewidth)
    return ax
end

"""
    denseparameterraysplot!(ax, center, zoom; resolution = (1000, 1000), supersample = 3,
                            escape_radius = 100, max_iterations = 500, colormap = :grayC,
                            interior_color, alpha = 1.0)

Draw the parameter rays at all angles ``k/2^n`` at once, by binary decomposition of
the exterior of the Mandelbrot set, into an existing `Axis`.

Each escaping ``c`` is colored by the half-plane containing ``z_n = f_c^{∘n}(0)`` at
the first ``n`` with ``|z_n| > `` `escape_radius`. Since ``z_n ≈ Φ_M(c)^{2^{n-1}}``,
this color is the ``n``th binary digit of the external angle of ``c``, and the edges
between colors are the parameter rays at angles ``k/2^n``. This is the parameter-plane
version of `juliasetplot(c, bounds; binary_decomposition = true)` for dynamic rays.

To avoid aliasing into static where the cells are smaller than a pixel, each
sample's digit fades toward grey as its cell (about ``|z_n|/|dz_n/dc|`` across)
shrinks below a pixel, and each pixel averages `supersample × supersample` samples.
A pixel is drawn as interior when most of its samples are.
"""
function denseparameterraysplot!(ax, center, zoom; resolution = (1000, 1000),
        supersample::Int = 3, escape_radius = 100, max_iterations::Int = 500,
        colormap = :grayC, interior_color = RGBf(172/255, 88/255, 214/255), alpha = 1.0)
    xs, ys, pic = _binarydecomposition(center, zoom, resolution, supersample,
        escape_radius, max_iterations)
    heatmap!(ax, xs, ys, pic; colormap, colorrange = (0, 1), nan_color = interior_color, alpha)
    return ax
end

"""
    densedynamicraysplot!(ax, c, center, zoom; resolution = (1000, 1000), supersample = 3,
                          escape_radius = 100, max_iterations = 500, colormap = :grayC,
                          interior_color, alpha = 1.0)

Draw the dynamic rays of ``z^2 + c`` at all angles ``k/2^n`` at once, by binary
decomposition of the exterior of the filled Julia set, into an existing `Axis`.

This is [`denseparameterraysplot!`](@ref) in the dynamical plane: each escaping
``z`` is colored by the half-plane containing its ``n``th iterate, the first outside
`escape_radius`. For `c = 0` the filled Julia set is the closed unit disk and the
``n``th iterate of ``w`` is exactly ``w^{2^{n-1}}``, so the picture is the binary
decomposition of the exterior of M carried over by ``Φ_M``.
"""
function densedynamicraysplot!(ax, c, center, zoom; resolution = (1000, 1000),
        supersample::Int = 3, escape_radius = 100, max_iterations::Int = 500,
        colormap = :grayC, interior_color = RGBf(172/255, 88/255, 214/255), alpha = 1.0)
    xs, ys, pic = _binarydecomposition(center, zoom, resolution, supersample,
        escape_radius, max_iterations; julia = c)
    heatmap!(ax, xs, ys, pic; colormap, colorrange = (0, 1), nan_color = interior_color, alpha)
    return ax
end

# Supersampled binary decomposition on a grid of pixel centers: each entry is the
# mean of `assignbinary` over the escaping samples of that pixel, or NaN when most
# of its samples do not escape within `maxiter`. Samples are parameters c, iterating
# z ↦ z² + c from z₁ = c, or, with `julia = c`, points z₁ of the dynamical plane of
# z ↦ z² + c.
function _binarydecomposition(center, zoom, resolution, supersample, R, maxiter;
        fade = true, julia = nothing)
    w, h = resolution
    halfw = zoom / 2
    halfh = halfw * h / w
    xs = LinRange(real(center) - halfw, real(center) + halfw, w)
    ys = LinRange(imag(center) - halfh, imag(center) + halfh, h)
    dx, dy = step(xs), step(ys)
    pixel = max(dx, dy)
    s = supersample
    R2 = Float64(R)^2
    isparameter = julia === nothing
    c0 = isparameter ? 0.0im : ComplexF64(julia)
    dc = isparameter ? 1.0 : 0.0      # d(z² + c)/d(sample) picks up dc/d(sample)
    pic = Matrix{Float64}(undef, w, h)
    for j in 1:h, i in 1:w
        total, ninterior = 0.0, 0
        for b in 1:s, a in 1:s
            p = complex(xs[i] + ((a - 0.5) / s - 0.5) * dx, ys[j] + ((b - 0.5) / s - 0.5) * dy)
            c = isparameter ? p : c0
            # as in `escapetime`: z₁ = p, tested before each iteration; dz = dz/dp
            z, dz, n = p, one(p), 1
            while n <= maxiter && abs2(z) <= R2
                dz = 2z * dz + dc
                z = z * z + c
                n += 1
            end
            if n > maxiter
                ninterior += 1
            else
                # The cell containing p has size about |z|/|dz| in the plane. Where
                # that is below a pixel, fade its digit toward grey rather than alias.
                weight = fade ? clamp(abs(z) / (abs(dz) * pixel), 0.0, 1.0) : 1.0
                total += 0.5 + (assignbinary((n, z)) - 0.5) * weight
            end
        end
        pic[i, j] = 2ninterior > s^2 ? NaN : total / (s^2 - ninterior)
    end
    return xs, ys, pic
end

"""
    denseparameterraysplot(center, zoom; kwargs...)

Draw the parameter rays at all angles ``k/2^n`` at once, by binary decomposition.
Creates a new `Figure` and `Axis`. See [`denseparameterraysplot!`](@ref).
"""
function denseparameterraysplot(center, zoom; kwargs...)
    fig = Figure()
    ax = Axis(fig[1, 1]; aspect = DataAspect())
    denseparameterraysplot!(ax, center, zoom; kwargs...)
    return fig, ax
end

"""
    parameterraysplot!(ax, angles; depth = 30, box = nothing, kwargs...)

Plot the parameter rays of the Mandelbrot set at the given external angles
(a `Rational` or a vector of them) into an existing `Axis`.

If `box = (xmin, xmax, ymin, ymax)` is given, the axis is limited to that box and
each ray is labelled with its angle outside the box, where it crosses the edge.
The labels replace the axis' coordinate ticks.
"""
function parameterraysplot!(ax, angles; depth::Int = 30, box = nothing, kwargs...)
    angles = vcat(angles)
    rays = [parameterray(θ; depth) for θ in angles]
    plotrays!(ax, rays; kwargs...)
    if box !== nothing
        labels = ["$(numerator(θ))/$(denominator(θ))" for θ in angles]
        _labelrays!(ax, rays, labels, box)
    end
    return ax
end

# Where the ray (ordered outside to inside) first enters the box: the edge it
# crosses and the crossing point, or `nothing` if it never enters.
function _boxentry(ray, (xmin, xmax, ymin, ymax))
    inside(p) = xmin <= real(p) <= xmax && ymin <= imag(p) <= ymax
    i = findfirst(inside, ray)
    (i === nothing || i == 1) && return nothing
    a, b = ray[i - 1], ray[i]
    # b is inside, so the entry point is where a→b crosses the last of the
    # half-planes that a violates.
    t, side = 0.0, :none
    for (violated, s, num, den) in (
            (real(a) < xmin, :left, xmin - real(a), real(b) - real(a)),
            (real(a) > xmax, :right, xmax - real(a), real(b) - real(a)),
            (imag(a) < ymin, :bottom, ymin - imag(a), imag(b) - imag(a)),
            (imag(a) > ymax, :top, ymax - imag(a), imag(b) - imag(a)))
        if violated && num / den > t
            t, side = num / den, s
        end
    end
    return side, a + t * (b - a)
end

# Label each ray at the edge of the box where it enters, using tick labels: the
# bottom and left on `ax`, the top and right on a transparent axis linked to it.
function _labelrays!(ax, rays, labels, box)
    ticks = Dict(s => (Float64[], String[]) for s in (:left, :right, :bottom, :top))
    for (ray, label) in zip(rays, labels)
        hit = _boxentry(ray, box)
        hit === nothing && continue
        side, p = hit
        push!(ticks[side][1], side in (:left, :right) ? imag(p) : real(p))
        push!(ticks[side][2], label)
    end
    gc = Makie.GridLayoutBase.gridcontent(ax)
    overlay = Axis(gc.parent[gc.span.rows, gc.span.cols];
        xaxisposition = :top, yaxisposition = :right, aspect = ax.aspect[],
        backgroundcolor = :transparent)
    hidespines!(overlay)
    hidedecorations!(overlay; ticklabels = false, ticks = false)
    linkaxes!(ax, overlay)
    limits!(ax, box...)
    limits!(overlay, box...)
    # An empty tick list breaks the layout, so an edge with no labels hides its ticks.
    for (a, xside, yside) in ((ax, :bottom, :left), (overlay, :top, :right))
        a.xgridvisible = false
        a.ygridvisible = false
        if isempty(ticks[xside][1])
            a.xticksvisible = false
            a.xticklabelsvisible = false
        else
            a.xticks = ticks[xside]
        end
        if isempty(ticks[yside][1])
            a.yticksvisible = false
            a.yticklabelsvisible = false
        else
            a.yticks = ticks[yside]
        end
    end
    return ax
end

"""
    parameterraysplot(angles; depth = 30, kwargs...)

Plot the parameter rays of the Mandelbrot set at the given external angles
(a `Rational` or a vector of them). Creates a new `Figure` and `Axis`.
"""
function parameterraysplot(angles; depth::Int = 30, kwargs...)
    rays = [parameterray(θ; depth) for θ in vcat(angles)]
    return plotrays(rays; kwargs...)
end
