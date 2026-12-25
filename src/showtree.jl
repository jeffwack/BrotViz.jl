# Shared helpers

function _tree_node_labels(nodes, criticalorbit)
    labels = String[]
    for node in nodes
        idx = findall(x->x==node, criticalorbit.items)
        if isempty(idx)
            push!(labels, repr("text/plain", node))
        else
            push!(labels, string(idx[1]-criticalorbit.preperiod-1))
        end
    end
    return labels
end

# Node colours come from the oriented tree's 0/1 labelling, so no embedding is needed.
function _colored_tree_data(htree::OrientedHubbardTree; colorscheme=DEFAULT_TREE_COLORSCHEME)
    (E, nodes) = Mandelbrot.adjlist(htree.adj)
    nodetypes = classify_nodes(nodes, htree)
    nodecolors = [colorscheme[t] for t in nodetypes]
    edgecolorfn = (ii, n) -> edge_color(nodetypes[ii], nodetypes[n], colorscheme)
    return E, nodes, nodecolors, edgecolorfn
end

function _tree_data(H::HubbardTree)
    (E, nodes) = Mandelbrot.adjlist(H.adj)
    return E, nodes, "black", nothing
end

# Convert a TreeLayout (y-down screen convention) into Makie Points
# (y-up world). Flips y so root appears at the top in Makie plots.
function _layout_points(layout::TreeLayout{<:Real})
    return [Point(Float64(p[1]), -Float64(p[2])) for p in layout.positions]
end


# ============================================================================
# Embedded Tree Plot (Rational only — requires EmbeddedHubbardTree)
# ============================================================================

function embeddedtreeplot!(ax, angle::Rational;
        show_rays=true, show_julia=true, node_size=10,
        ray_colormap=:rainbow, julia_resolution=20,
        colorscheme=DEFAULT_TREE_COLORSCHEME, show_labels=true)

    EHT = EmbeddedHubbardTree(angle)
    htree = EHT.htree
    EdgeList, Nodes, nodecolors, edgecolorfn = _colored_tree_data(htree; colorscheme)
    criticalorbit = orbit(shift, htree.criticalpoint)

    # Julia set background
    if show_julia
        julia = inverseiterate(EHT.parameter, julia_resolution)
        scatter!(ax, real(julia), imag(julia), markersize=1, color=:black)
    end

    # Edges
    for (ii, p) in enumerate(EdgeList)
        for n in p
            cmplxedge = EHT.edges[Set([Nodes[ii], Nodes[n]])][2]
            realedge = Point.(real.(cmplxedge), imag.(cmplxedge))
            col = edgecolorfn(ii, n)
            lines!(ax, realedge, color=col, linewidth=1, transparency=true, overdraw=true)
        end
    end

    # External rays
    if show_rays
        rays = collect(values(EHT.rays))
        nrays = length(rays)
        for (j, ray) in enumerate(rays)
            lines!(ax, real(ray), imag(ray), color=get(ColorSchemes.rainbow, float(j)/float(nrays)))
        end
    end

    # Nodes
    zvalues = [EHT.vertices[node] for node in Nodes]
    pos = Point.(real.(zvalues), imag.(zvalues))
    scatter!(ax, pos, color=nodecolors, markersize=node_size)

    # Labels
    if show_labels
        labels = _tree_node_labels(Nodes, criticalorbit)
        text!(ax, pos, text=labels)
    end

    return ax
end

# ============================================================================
# Generation Tree Plot (HubbardTree or Rational)
# ============================================================================

# Generic, layout-driven tree renderer. Any TreeLayout (generations, RT,
# future ASCII-via-promotion) plugs in here.
function treeplot!(ax, H::HubbardTree, layout::TreeLayout{<:Real};
                   show_labels=true, node_size=10)
    E, nodes, _, _ = _tree_data(H)
    pos = _layout_points(layout)

    for (ii, p) in enumerate(E)
        for n in p
            lines!(ax, [pos[ii], pos[n]], linewidth=1, color="black")
        end
    end
    scatter!(ax, pos, color="black", markersize=node_size)

    if show_labels
        criticalorbit = orbit(shift, H.criticalpoint)
        labels = _tree_node_labels(nodes, criticalorbit)
        text!(ax, pos, text=labels)
    end
    return ax
end

# Colored variant: an angle determines an oriented Hubbard tree, whose 0/1
# labelling gives per-node color info.
function treeplot!(ax, angle::Rational, layout::TreeLayout{<:Real};
                   colorscheme=DEFAULT_TREE_COLORSCHEME,
                   show_labels=true, node_size=10)
    htree = OrientedHubbardTree(angle)
    E, nodes, nodecolors, edgecolorfn = _colored_tree_data(htree; colorscheme)
    pos = _layout_points(layout)

    for (ii, p) in enumerate(E)
        for n in p
            lines!(ax, [pos[ii], pos[n]], linewidth=1, color=edgecolorfn(ii, n))
        end
    end
    scatter!(ax, pos, color=nodecolors, markersize=node_size)

    if show_labels
        criticalorbit = orbit(shift, htree.criticalpoint)
        labels = _tree_node_labels(nodes, criticalorbit)
        text!(ax, pos, text=labels)
    end
    return ax
end

# ── Backwards-compatible wrappers (default layout = generations) ────────────

generationtreeplot!(ax, H::HubbardTree; kwargs...) =
    treeplot!(ax, H, generation_layout(H); kwargs...)

function generationtreeplot!(ax, angle::Rational; kwargs...)
    htree = OrientedHubbardTree(angle)
    treeplot!(ax, angle, generation_layout(htree); kwargs...)
end

function treeplot(input; layout::Symbol=:generation, kwargs...)
    fig = Figure()
    ax = Axis(fig[1, 1])
    treeplot!(ax, input; layout=layout, kwargs...)
    return fig, ax
end

function treeplot!(ax, H::HubbardTree; layout::Symbol=:generation, kwargs...)
    lo = layout == :generation ? generation_layout(H) :
         layout == :rt         ? reingold_tilford_layout(H) :
         throw(ArgumentError("unknown layout :$layout"))
    treeplot!(ax, H, lo; kwargs...)
end

function treeplot!(ax, angle::Rational; layout::Symbol=:generation, kwargs...)
    htree = OrientedHubbardTree(angle)
    lo = layout == :generation ? generation_layout(htree) :
         layout == :rt         ? reingold_tilford_layout(htree) :
         throw(ArgumentError("unknown layout :$layout"))
    treeplot!(ax, angle, lo; kwargs...)
end


# ============================================================================
# Convenience functions
# ============================================================================

function embeddedtreeplot(angle::Rational; kwargs...)
    fig = Figure()
    ax = Axis(fig[1,1])
    embeddedtreeplot!(ax, angle; kwargs...)
    limits!(ax, -2, 2, -2, 2)
    return fig, ax
end

function generationtreeplot(input; kwargs...)
    fig = Figure()
    ax = Axis(fig[1,1])
    generationtreeplot!(ax, input; kwargs...)
    return fig, ax
end

function kneadingtable(angles::Vector{<:Rational})
    nrows = length(angles)
    height = 400
    width = 600
    fig = Figure(size=(width, height))

    for (row, angle) in enumerate(angles)
        K = KneadingSequence(angle)
        ia = InternalAddress(K)
        H = HubbardTree(ia)

        Label(fig[row, 1], repr("text/plain", K), tellwidth=false)
        Label(fig[row, 2], repr("text/plain", ia), tellwidth=false)

        ax = Axis(fig[row, 3], aspect=1, height=height/nrows, limits=(-1, 1, -1, 1))
        hidedecorations!(ax)
        hidespines!(ax)
        generationtreeplot!(ax, H; show_labels=false)
    end

    return fig
end

# ============================================================================
# Legacy functions
# ============================================================================

# Draw the edges of an EmbeddedHubbardTree (its `edges` field), at half scale.
function plotedges!(ax, edgevectors)
    for edge in edgevectors
        line = edge[2][2]
        lines!(ax, real.(line)/2, imag.(line)/2, color="black")
    end
    return ax
end

function plotedges(edgevectors)
    fig = Figure(size=(1000, 1000))
    ax = Axis(fig[1, 1], aspect=DataAspect())
    plotedges!(ax, edgevectors)
    return fig, ax
end

# Animate the embedding: frame k shows the tree after k refinement passes.
# Points grow roughly 8-fold per pass, so keep `frames` small (≤ 6).
function embedanim(OHT::OrientedHubbardTree, frames; filename="embedding.gif")
    edgelist = [EmbeddedHubbardTree(OHT; refinements=k).edges for k in 0:frames]
    fig = Figure(size=(1000, 1000))
    ax = Axis(fig[1, 1], aspect=DataAspect())
    record(fig, filename, eachindex(edgelist), framerate=3) do ii
        empty!(ax)
        plotedges!(ax, edgelist[ii])
    end
end

embedanim(AIA::AngledInternalAddress, frames; kwargs...) = embedanim(OrientedHubbardTree(AIA), frames; kwargs...)
embedanim(angle::Rational, frames; kwargs...) = embedanim(OrientedHubbardTree(angle), frames; kwargs...)

function showtree!(ax, angle::Rational; refinements=5)
    return plotedges!(ax, EmbeddedHubbardTree(angle; refinements).edges)
end

function showtree(angle::Rational; kwargs...)
    fig = Figure(size=(500, 500))
    ax = Axis(fig[1, 1], aspect=DataAspect())
    showtree!(ax, angle; kwargs...)
    return fig, ax
end
