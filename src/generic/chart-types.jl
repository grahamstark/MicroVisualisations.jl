#=
Chart data: what a chart shows, with no Makie in it. `render` in
makie-charts.jl draws them. Histograms are binned here, when the data is
built, so a chart holds a few hundred numbers rather than the microdata.

Colours are anything Makie accepts: a Symbol, a `(Symbol, alpha)` tuple, or a
Colors.jl colour.
=#

"A labelled vertical line, such as a mean or a poverty line."
struct RefLine
    label :: String
    value :: Float64
    colour
    linestyle :: Symbol
end
RefLine( label, value; colour=:grey16, linestyle=:dash ) = RefLine( label, value, colour, linestyle )

"""
    HistSeries( edges, counts, colours; label=nothing )

Binned (weighted) counts. `colours` is one colour for every bar, or a vector
with one per bin, e.g. shading by decile. See `weighted_bins`.
"""
struct HistSeries
    edges :: Vector{Float64}
    counts :: Vector{Float64}
    colours
    label :: Union{Nothing,String}
    function HistSeries( edges, counts, colours; label=nothing )
        length( edges ) == length( counts ) + 1 ||
            throw( DimensionMismatch( "$(length(edges)) bin edges for $(length(counts)) counts; need one more edge than counts" ))
        (colours isa AbstractVector) && (length( colours ) != length( counts )) &&
            throw( DimensionMismatch( "$(length(colours)) colours for $(length(counts)) bins" ))
        new( edges, counts, colours, label )
    end
end

"""
    weighted_bins( values, weights, edges )

Weighted counts of `values` in the bins `[edges[i], edges[i+1])`. Values
below the first edge, or on or beyond the last one, aren't counted (as with
Makie's `hist`).
"""
function weighted_bins( values :: AbstractVector, weights :: AbstractVector, edges :: AbstractVector )::Vector{Float64}
    h = fit( Histogram, values, Weights( weights ), edges; closed=:left )
    return Float64.( h.weights )
end

"""
Bar colours that switch between `input_colours[1]` and `[2]` each time the
bars cross a break, such as a decile boundary. Approximate: a bar is coloured
by its lower edge.

* `edges`: histogram bin edges, e.g every £10
* `breaks`: the upper bounds of each group, e.g. the 10 decile boundaries
"""
function alternating_shading( input_colours, edges::AbstractVector, breaks::AbstractVector )::Vector
    length( input_colours ) >= 2 || throw(ArgumentError("need at least 2 colours; got $(length(input_colours))"))
    nbins = length(edges)-1
    nbreaks = length(breaks)
    colours = fill(input_colours[1],nbins)
    group = 1
    colourno = 1
    for i in 1:nbins
        # the top group has no upper boundary to cross, so stop there
        if (group < nbreaks) && (edges[i] > breaks[group])
            colourno = colourno == 1 ? 2 : 1
            group += 1
        end
        colours[i] = input_colours[colourno]
    end
    return colours
end

"""
Bar colours by tax band: one shade of the Colors.jl colormap named
`colourstr` (e.g. "Blues") per rate, getting darker in higher bands.

* `rates`: fractions, not percentages;
* `bands`: band upper limits; one fewer than `rates` if the top band is open.

Returns the bar colours and the colour map; band `i` has colour `colmap[i+1]`.
"""
function rate_shading(
    colourstr::String,
    edges::AbstractVector,
    rates::AbstractVector,
    bands::AbstractVector )
    all(rates .<= 1.0) || throw(ArgumentError("tax rates must be fractions, not percentages; got $rates"))
    lr = length(rates)
    lb = length(bands)
    (lr - lb) in 0:1 || throw(ArgumentError("need as many bands as rates, or one fewer; got $lr rates and $lb bands"))
    cbands = collect(Float64, bands)
    if lr > lb
        push!( cbands, Inf )
    end
    nbins = length(edges)-1
    # rates are often too close together to shade by the rate itself
    colmap = colormap(colourstr, lr+2)[2:end] # 1st one is usually too light
    colours = fill( colmap[1], nbins )
    rb = 1
    colno = 2
    for i in 1:nbins
        # stop after the last band, else we'd index past the end of `cbands` and `colmap`
        if (rb <= length(cbands)) && (colno < length(colmap)) && (edges[i] >= cbands[rb]) # next shade
            rb += 1
            colno += 1
        end
        colours[i] = colmap[colno]
    end
    return colours, colmap
end

"""
    StepLine( xs, ys; colour, ylabel, ylims )

A step function drawn over a chart on its own right-hand axis, such as a
schedule of tax rates. See `rate_schedule`.
"""
struct StepLine
    xs :: Vector{Float64}
    ys :: Vector{Float64}
    colour
    ylabel :: String
    ylims :: Tuple{Float64,Float64}
end
StepLine( xs, ys; colour=:black, ylabel="", ylims=(0.0,100.0) ) = StepLine( xs, ys, colour, ylabel, ylims )

"""
A tax schedule as a `StepLine`: `rates` (fractions) against income, with
band limits `bands`, out to `endx`. Rates are shown as percentages.
"""
function rate_schedule( rates::AbstractVector, bands::AbstractVector, endx::Real; colour=:black )::StepLine
    b = Float64[]
    r = Float64[]
    nr = length(rates)
    nb = length(bands)
    if nr == nb
        nb -= 1  # skip top band if set to a big number
    end
    band = 0.0
    for i in 1:nr
        push!(b,band)
        if i <= nb
            band = bands[i]
            push!(b,band)
        else
            push!(b,endx)
        end
        push!(r,rates[i]*100)
        push!(r,rates[i]*100)
    end
    return StepLine( b, r; colour, ylabel="Marginal Rate (%)", ylims=(0.0,100.0))
end

"""
A histogram chart: one or more `HistSeries` (overlaid), vertical reference
lines, an optional colour key (`key` is label => colour, under `key_title`),
and an optional `StepLine` on a right-hand axis.
"""
Base.@kwdef struct HistogramChart
    series :: Vector{HistSeries}
    reflines :: Vector{RefLine} = RefLine[]
    key :: Vector{Pair{String,Any}} = Pair{String,Any}[]
    key_title :: String = ""
    overlay :: Union{Nothing,StepLine} = nothing
    title :: String = ""
    subtitle :: String = ""
    xlabel :: String = ""
    ylabel :: String = ""
    legend :: Bool = true
    legend_position :: Symbol = :rt
    yticklabels :: Bool = true
    thousands_ticks :: Bool = true
    xmax :: Union{Nothing,Float64} = nothing
    "x tick positions; `nothing` for Makie's default"
    xticks :: Union{Nothing,Vector{Float64}} = nothing
end

"Weighted values for a density plot. This one holds microdata."
struct DensitySeries
    values :: AbstractVector{Float64}
    weights :: AbstractVector{Float64}
    label :: String
    colour
end

Base.@kwdef struct DensityChart
    series :: Vector{DensitySeries}
    title :: String = ""
    xlabel :: String = ""
    ylabel :: String = ""
    legend :: Bool = true
end

"Vertical bars, one per value, e.g. the change in income for each decile."
Base.@kwdef struct BarChart
    values :: Vector{Float64}
    title :: String = ""
    xlabel :: String = ""
    ylabel :: String = ""
    "the y axis always runs from at least -minspan to minspan"
    minspan :: Float64 = 1.0
end

"""
    GroupedBarChart( categories, series; labels, colours, ... )

Bars side by side for each category, one bar per series: e.g. the mean of
something by decile, before and after. `series[j][i]` is the value of series
`j` in category `i`. With `bar_labels`, each bar is labelled with its value
(formatted by `label_format`).
"""
Base.@kwdef struct GroupedBarChart
    categories :: Vector{String}
    series :: Vector{Vector{Float64}}
    labels :: Vector{String}
    colours :: Vector
    title :: String = ""
    subtitle :: String = ""
    xlabel :: String = ""
    ylabel :: String = ""
    bar_labels :: Bool = true
    label_format :: Function = gf0
    legend_position :: Symbol = :lt
    function GroupedBarChart( categories, series, labels, colours, title, subtitle, xlabel, ylabel, bar_labels, label_format, legend_position )
        n = length( categories )
        all( s -> length( s ) == n, series ) ||
            throw( DimensionMismatch( "every series needs one value per category ($n); got lengths $(length.(series))" ))
        (length( labels ) == length( series ) && length( colours ) == length( series )) ||
            throw( DimensionMismatch( "$(length(series)) series, $(length(labels)) labels and $(length(colours)) colours" ))
        new( string.( categories ), series, string.( labels ), colours, title, subtitle, xlabel, ylabel, bar_labels, label_format, legend_position )
    end
end

"""
Lorenz curves before and after. `popshare` are the cumulative population
shares (not including 0), `pre` and `post` the matching income shares.
"""
Base.@kwdef struct LorenzChart
    popshare :: Vector{Float64}
    pre :: Vector{Float64}
    post :: Vector{Float64}
    title :: String = "Lorenz Curve"
    legend :: Bool = true
    linewidth :: Int = 2
end

"Points joined by a line, optionally each labelled with a character (a Makie marker)."
struct XYSeries
    x :: Vector{Float64}
    y :: Vector{Float64}
    point_labels :: Union{Nothing,Vector{Char}}
    label :: String
    colour
end

"Budget constraints before and after: net against gross income."
Base.@kwdef struct BudgetConstraintChart
    pre :: XYSeries
    post :: XYSeries
    title :: String = ""
    xlabel :: String = ""
    ylabel :: String = ""
    point_labels :: Bool = true
    legend :: Bool = true
    linewidth :: Int = 2
end

const AnyChart = Union{HistogramChart,DensityChart,BarChart,GroupedBarChart,LorenzChart,BudgetConstraintChart}

"""
    ChartGrid( panels; shape=:normal, thumbnail=false, linkx=[], linky=[] )

Charts laid out in a grid: `panels[row,col]` is a chart or `nothing`.
`shape` is `:normal`, `:double_height` or `:square`. `linkx` and `linky` are
groups of `(row,col)` panels whose x (or y) axes are linked.
"""
struct ChartGrid
    panels :: Matrix{Union{Nothing,AnyChart}}
    shape :: Symbol
    thumbnail :: Bool
    linkx :: Vector{Vector{Tuple{Int,Int}}}
    linky :: Vector{Vector{Tuple{Int,Int}}}
    function ChartGrid( panels :: AbstractMatrix; shape=:normal, thumbnail=false, linkx=Vector{Tuple{Int,Int}}[], linky=Vector{Tuple{Int,Int}}[] )
        shape in (:normal, :double_height, :square) || throw(ArgumentError("unknown shape $shape"))
        p = Matrix{Union{Nothing,AnyChart}}( panels )
        for group in vcat( linkx, linky ), (r,c) in group
            isnothing( p[r,c] ) && throw(ArgumentError("can't link the axis of empty panel ($r,$c)"))
        end
        new( p, shape, thumbnail, linkx, linky )
    end
end

"A grid with one chart."
ChartGrid( chart :: AnyChart; kw... ) = ChartGrid( fill( chart, 1, 1 ); kw... )
