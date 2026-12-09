#=
Makie renderers for the chart types.

Thread safety: every Makie call here names its axis or figure explicitly.
Never call `axislegend()`, `text!(x, y; ...)` etc. without an axis: they
then use Makie's global `current_axis()`, which is shared by every thread,
so a legend can land on another request's figure, or throw.
=#

const GOLDEN_RATIO = 1.618

"""
Makie doesn't promise that rendering is thread-safe, so all rendering
(`save`, `show` to SVG/PNG) goes through this lock. Building figures can still
happen in parallel; only the drawing is serialised.
"""
const RENDER_LOCK = ReentrantLock()

function make_default_fig(; thumbnail = false, double_height=false, square=false )::Figure
    x,fontsize = thumbnail ? (400, 10) : (2100, 25)
    y = Int( floor( x/GOLDEN_RATIO))
    if double_height
        y *= 2
    elseif square
        y = x
    end
    return Figure(size=(x,y), fontsize = fontsize, fonts = (; regular = "Gill Sans"))
end

function draw!( gp, c :: HistogramChart )::Axis
    ax = Axis( gp;
        title=c.title,
        subtitle=c.subtitle,
        xlabel=c.xlabel,
        ylabel=c.ylabel,
        yticklabelsvisible=c.yticklabels,
        ytickformat=(c.thousands_ticks ? gft : Makie.automatic ),
        xticks=(isnothing( c.xticks ) ? Makie.automatic : c.xticks ))
    for s in c.series
        centres = (s.edges[1:end-1] .+ s.edges[2:end]) ./ 2
        barplot!( ax, centres, s.counts;
            width=diff( s.edges ),
            gap=0,
            strokewidth=0,
            color=s.colours,
            label=s.label )
    end
    # vlines span the whole axis whatever the population scale
    for r in c.reflines
        vlines!( ax, [r.value]; color=r.colour, label=r.label, linestyle=r.linestyle )
    end
    if c.legend && ! (isempty( c.reflines ) && all( s -> isnothing( s.label ), c.series ))
        axislegend( ax; position=c.legend_position )
    end
    if ! isempty( c.key )
        axislegend( ax, [PolyElement( color=col ) for (_,col) in c.key], first.( c.key ), c.key_title; position=:rc )
    end
    if ! isnothing( c.xmax )
        xlims!( ax, 0, c.xmax )
    end
    if ! isnothing( c.overlay )
        o = c.overlay
        ax2 = Axis( gp;
            yaxisposition = :right,
            xticksvisible=false,
            xlabelvisible=false,
            xticklabelsvisible = false,
            ylabel=o.ylabel )
        ylims!( ax2, o.ylims... )
        lines!( ax2, o.xs, o.ys; color=o.colour, linewidth=3 )
        hidespines!( ax2 )
        linkxaxes!( ax, ax2 )
    end
    return ax
end

function draw!( gp, c :: DensityChart )::Axis
    ax = Axis( gp; title=c.title, xlabel=c.xlabel, ylabel=c.ylabel )
    for s in c.series
        density!( ax, s.values; weights=s.weights, label=s.label, color=s.colour )
    end
    c.legend && axislegend( ax; position = :rt )
    return ax
end

function draw!( gp, c :: BarChart )::Axis
    ax = Axis( gp; title=c.title, ylabel=c.ylabel, xlabel=c.xlabel )
    ylims!( ax, min( -c.minspan, minimum( c.values )), max( c.minspan, maximum( c.values )))
    barplot!( ax, c.values )
    return ax
end

function draw!( gp, c :: GroupedBarChart )::Axis
    ncat = length( c.categories )
    ax = Axis( gp; title=c.title, subtitle=c.subtitle, xlabel=c.xlabel, ylabel=c.ylabel,
        xticks=(1:ncat, c.categories) )
    nser = length( c.series )
    x = repeat( 1:ncat, nser )
    group = repeat( 1:nser; inner=ncat )
    values = reduce( vcat, c.series )
    colours = reduce( vcat, [fill( col, ncat ) for col in c.colours] )
    if c.bar_labels
        barplot!( ax, x, values; dodge=group, color=colours, bar_labels=:y, label_formatter=c.label_format )
    else
        barplot!( ax, x, values; dodge=group, color=colours )
    end
    lo, hi = min( 0.0, minimum( values )), max( 0.0, maximum( values ))
    ylims!( ax, lo * 1.15, hi * 1.15 ) # room for the bar labels
    axislegend( ax, [PolyElement( color=col ) for col in c.colours], c.labels; position=c.legend_position )
    return ax
end

function draw!( gp, c :: LorenzChart )::Axis
    ax = if c.legend
        Axis( gp; title=c.title, xlabel="Population Share", ylabel="Income Share" )
    else
        Axis( gp; title=c.title )
    end
    labels = c.legend ? ["Pre", "Post"] : [nothing, nothing]
    ps = [0.0; c.popshare]
    lines!( ax, ps, [0.0; c.pre]; label=labels[1], color=PRE_COLOUR_BOLD, linewidth=c.linewidth )
    lines!( ax, ps, [0.0; c.post]; label=labels[2], color=POST_COLOUR_BOLD, linewidth=c.linewidth )
    lines!( ax, [0,1], [0,1]; color=:grey, linewidth=c.linewidth )
    c.legend && axislegend( ax; position = :rc )
    return ax
end

"""
Label offsets for the budget constraint points, alternately below and above
the point, so neighbouring labels don't overlap.
"""
label_offsets( n :: Integer ) = [isodd(i) ? (0,-10) : (0,10) for i in 1:n]

function draw!( gp, c :: BudgetConstraintChart )::Axis
    pre, post = c.pre, c.post
    xmax = max( maximum( pre.x ), maximum( post.x ))*1.1
    ymax = max( maximum( pre.y ), maximum( post.y ))*1.1
    ax = Axis( gp; xlabel=c.xlabel, ylabel=c.ylabel, title=c.title )
    ylims!( ax, 0, ymax )
    xlims!( ax, -10, xmax )
    # diagonal gross=net
    lines!( ax, [0,xmax], [0, ymax]; color=:lightgrey )
    for s in (pre, post)
        lines!( ax, s.x, s.y; color=s.colour, label=s.label, linewidth=c.linewidth )
        scatter!( ax, s.x, s.y; markersize=5, color=s.colour )
        if c.point_labels && ! isnothing( s.point_labels )
            scatter!( ax, s.x, s.y; marker=s.point_labels, marker_offset=label_offsets( length( s.x )), markersize=15, color=s.colour )
        end
    end
    c.legend && axislegend( ax; position = :rc )
    return ax
end

"""
    render( grid :: ChartGrid )::Figure
    render( chart; kw... )::Figure

Draw a grid of charts (or one chart) as a Makie `Figure`. This only builds the
figure; rendering it to SVG or PNG (`fig_to_svg_string`, `save`) is separate.
"""
function render( g :: ChartGrid )::Figure
    f = make_default_fig(; thumbnail=g.thumbnail, double_height=(g.shape == :double_height), square=(g.shape == :square))
    axes = Dict{Tuple{Int,Int},Axis}()
    for I in CartesianIndices( g.panels )
        p = g.panels[I]
        isnothing( p ) && continue
        axes[Tuple(I)] = draw!( f[I[1],I[2]], p )
    end
    for group in g.linkx
        linkxaxes!( (axes[i] for i in group)... )
    end
    for group in g.linky
        linkyaxes!( (axes[i] for i in group)... )
    end
    return f
end

render( c :: AnyChart; kw... )::Figure = render( ChartGrid( c; kw... ))

function fig_to_svg_string( f::Figure )::String
    buf = IOBuffer()
    lock(RENDER_LOCK) do
        show(buf, MIME"image/svg+xml"(), f)
    end
    return String(take!(buf))
end

"""
Save every figure in `figs` (a NamedTuple of `OneEntry`) to `dir` as `<name>.<ext>`.
"""
function dump_images( dir::String, figs :: NamedTuple; ext="svg" )
    for (k,v) in pairs( figs )
        fname = joinpath( dir, "$(k).$(ext)")
        lock(RENDER_LOCK) do
            save( fname, v.data)
        end
    end
end
