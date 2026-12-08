#=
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
    x,fontsize = if thumbnail
        400,
        10
    else
        2100,
        25
    end
    y = Int( floor( x/GOLDEN_RATIO))
    if double_height
        y *= 2
    elseif square
        y = x
    end
    return Figure(size=(x,y), fontsize = fontsize, fonts = (; regular = "Gill Sans"))
end

"""
List of colours for barcharts that change from col1->col2 and back
when the bars step over a decile. Approximate.
* `bins`: breaks e.g every £10
* `deciles` 10x4 matrix from PovertyInequality - we want :,3 - decile breaks
"""
function make_colourbins( input_colours, bins::Vector, deciles::Matrix )
    length( input_colours ) >= 2 || throw(ArgumentError("need at least 2 colours; got $(length(input_colours))"))
    nbins = length(bins)-1
    ndeciles = size(deciles,1)
    colours = fill(input_colours[1],nbins)
    decile = 1
    colourno = 1
    for i in 1:nbins
        # the top group has no upper boundary to cross, so stop there
        # (else we'd index past the last row when the highest income is below the last bin)
        if (decile < ndeciles) && (bins[i] > deciles[decile,3]) # next decile - swap colour.
            colourno = if colourno == 1
                2
            else 
                1
            end
            decile += 1
        end
        colours[i] = input_colours[colourno]        
    end
    colours
end

"Incomes above this (£pw) are left out of the income histograms."
const HBAI_MAX_INCOME = 2200.0

"METRs at or above this (%) are left out of the METR histograms."
const METR_HIST_MAX = 120.0

"METRs above this (%) are capped here in the METR density plots."
const METR_DENSITY_CAP = 200.0

"""
The non-missing METRs (as `Float64`, so `median` etc. work) and their
weights for system `sysno`. METRs are missing for children, pensioners and so
on. Values are clamped to `[floor, cap]`.
"""
function nonmissing_metrs( results :: NamedTuple, sysno :: Int; floor=-Inf, cap=Inf )::Tuple
    ind = results.indiv[sysno]
    keep = .! ismissing.( ind.metr )
    metr = clamp.( Float64.( ind.metr[keep] ), floor, cap )
    return metr, ind.weight[keep]
end

"""
Weighted histogram of household incomes for one system, in bands of
`bandwidth`, shaded by decile, with lines at the mean, median and 60% of the
median. Negative incomes are counted in the first band; incomes over
`HBAI_MAX_INCOME` are left out (Makie drops values on or beyond the last edge).

* `results` STBOutput main results dump (incomes individual)
* `summary` STBOutput results summary dump (means, medians)
"""
function hbai_hist!(
    ax :: Axis,
    results :: NamedTuple,
    summary :: NamedTuple;
    bandwidth,
    sysno::Int,
    measure::Symbol,
    colours )
    edges = collect(0:bandwidth:HBAI_MAX_INCOME)
    ih = summary.income_hists[sysno] # this holds means & medians
    deccols = make_colourbins( colours, edges, summary.deciles[sysno] )
    incs = max.( 0.0, results.hh[sysno][!,measure] ) # negatives into the 1st band
    hist!( ax,
        incs;
        weights=results.hh[sysno].weighted_people,
        bins=edges,
        color = deccols )
    povline = ih.median*0.6
    # vlines span the whole axis whatever the population scale
    vlines!( ax, [ih.mean]; color=:chocolate4, label="Mean £$(gf2(ih.mean))", linestyle=:dash )
    vlines!( ax, [ih.median]; color=:grey16, label="Median £$(gf2(ih.median))", linestyle=:dash )
    vlines!( ax, [povline]; color=:olivedrab4, label="60% of median £$(gf2(povline))", linestyle=:dash )
    return ax
end

"""
kinda sorta copy of fig 5 from: https://www.gov.uk/government/statistics/households-below-average-income-for-financial-years-ending-1995-to-2024/households-below-average-income-an-analysis-of-the-uk-income-distribution-fye-1995-to-fye-2024

* `results` STBOutput main results dump (incomes individual)
* `summary` STBOutput results summary dump (means, medians)
"""
function draw_hbai_clone!(
    f :: Figure,
    results :: NamedTuple,
    summary :: NamedTuple;
    title :: AbstractString,
    subtitle :: AbstractString,
    bandwidth=10.0,
    sysno::Int,
    measure::Symbol,
    colours )
    ax = Axis( f[sysno,1],
        title=title,
        subtitle=subtitle,
        xlabel="£s pw, in £$(gf0(bandwidth)) bands; shaded bands represent deciles. Negative incomes shown at £0; incomes over £$(gf0(HBAI_MAX_INCOME)) not shown.",
        ylabel="Counts",
        ytickformat = gft)
    hbai_hist!( ax, results, summary; bandwidth, sysno, measure, colours )
    axislegend(ax)
    return ax
end

function draw_metrs!(
    f :: Figure,
    results :: NamedTuple;
    title   :: AbstractString,
    bandwidth=1.0,
    sysno::Int,
    colour )
    edges = collect(0:bandwidth:METR_HIST_MAX)
    ax = Axis( f[sysno,1],
              title=title,
              xlabel="Marginal Effective Tax Rates (METRS) (%) in $(bandwidth)% bands. Negative METRs shown at 0%; METRs of $(gf0(METR_HIST_MAX))% or more not shown.",
              ylabel="Counts",
              ytickformat = gft)
    metr, weight = nonmissing_metrs( results, sysno; floor=0.0 )
    mmean = mean( metr, Weights( weight ))
    mmedian = median( metr, Weights( weight ))
    hist!(ax,
          metr;
          weights=weight,
          bins=edges,
          color = colour )
    vlines!( ax, [mmean]; color=:chocolate4, label="Mean $(gf2(mmean))%", linestyle=:dash )
    vlines!( ax, [mmedian]; color=:grey16, label="Median $(gf2(mmedian))%", linestyle=:dash )
    axislegend(ax)
    return ax
end

function draw_metrs2!(
    f :: Figure,
    results :: NamedTuple;
    title   :: AbstractString,
    bandwidth=1.0
    )
    edges = collect(0:bandwidth:METR_HIST_MAX)
    ax = Axis( f[1,1],
              title=title,
              xlabel="Marginal Effective Tax Rates (METRS) (%) in $(bandwidth)% bands. Negative METRs shown at 0%; METRs of $(gf0(METR_HIST_MAX))% or more not shown.",
              ylabel="Counts",
              ytickformat = gft)
    for sysno in 1:2
        metr, weight = nonmissing_metrs( results, sysno; floor=0.0 )
        mmean = mean( metr, Weights( weight ))
        mmedian = median( metr, Weights( weight ))
        prepoststr,colour,boldcolour = if sysno == 1
            "Pre",
            PRE_COLOUR,
            PRE_COLOUR_BOLD
        else
            "Post",
            POST_COLOUR,
            POST_COLOUR_BOLD
        end
        hist!(ax,
              metr;
              weights=weight,
              bins=edges,
              label = "METRs - $(prepoststr)",
              color = colour )
        vlines!( ax, [mmean]; color=boldcolour, label="Mean - $(prepoststr): $(gf2(mmean))%", linestyle=:solid )
        vlines!( ax, [mmedian]; color=boldcolour, label="Median - $(prepoststr): $(gf2(mmedian))%", linestyle=:dot )
    end
    axislegend(ax)
    return ax
end

"""
Pre and post METRs on one chart, in 1% bands.

* `results` STBOutput main results dump (incomes individual)
"""
function draw_metrs2(
    settings::Settings,
    results :: NamedTuple )::Figure
    f = make_default_fig()
    draw_metrs2!( f, results;
                  title="METRs",
                  bandwidth=1 )
    return f
end

"""
Pre and post METRs as two charts, one above the other, in 2% bands.

* `results` STBOutput main results dump (incomes individual)
"""
function draw_metrs(
    settings::Settings,
    results :: NamedTuple )::Figure
    f = make_default_fig(;double_height=true)
    ax1 = draw_metrs!( f, results;
                           title="METRs: Pre",
                           sysno = 1,
                           bandwidth=2,
                           colour=PRE_COLOUR)
    ax2 = draw_metrs!( f, results;
                           title="METRs: Post",
                           sysno = 2,
                           bandwidth=2,
                           colour=POST_COLOUR)
    linkxaxes!( ax1, ax2 )
    linkyaxes!( ax1, ax2 )
    f
end


"""
* `results` STBOutput main results dump (incomes individual)
* `summary` STBOutput results summary dump (means, medians)
"""
function draw_hbai_thumbnail!(
    f :: Figure, 
    results :: NamedTuple, 
    summary :: NamedTuple;
    title :: AbstractString,
    col = 1,
    row = 2,
    bandwidth=20.0,
    sysno::Int,
    measure::Symbol,
    colours )
    ax = Axis( f[row,col], title=title, yticklabelsvisible=false)
    hbai_hist!( ax, results, summary; bandwidth, sysno, measure, colours )
    return ax
end

"""
Small version of the HBAI-style income histogram, with no legend.
"""
function draw_hbai_thumbnail(
    results :: NamedTuple,
    summary :: NamedTuple;
    title :: AbstractString,
    col = 1,
    row = 1,
    bandwidth=20.0,
    sysno::Int,
    measure::Symbol,
    colours )
    f = make_default_fig(;thumbnail=true)
    draw_hbai_thumbnail!(
        f,
        results,
        summary;
        title,
        col,
        row,
        bandwidth,
        sysno,
        measure,
        colours )
    f
end


function draw_deciles_barplot!( f::Figure, summary::NamedTuple; row=1, col=1, percentages = false, thumbnail=false )
    dch, ylabel = if percentages
        100.0 .* (summary.deciles[2][:, 4] .- summary.deciles[1][:, 4]) ./ summary.deciles[1][:, 4],
        "% Change"
    else
        summary.deciles[2][:, 4] .- summary.deciles[1][:, 4],
        "Change in £s per week"
    end
    ax = if thumbnail
        Axis(f[row,col] )
    else
        Axis(f[row,col]; title="Income Changes By Decile",
            ylabel=ylabel, xlabel="Decile" )
    end
    maxy = max( 1.0, maximum(dch))
    miny = min( -1.0, minimum(dch))
    ylims!( ax, miny, maxy )
    barplot!( ax, dch)
    ax
end

function draw_deciles_barplot( summary::NamedTuple; row=1, col=1, percentages = false, thumbnail=false )
    f = make_default_fig(;thumbnail=thumbnail)
    draw_deciles_barplot!( f, summary; row=row, col=col, percentages = percentages, thumbnail=thumbnail )
    f
end

function draw_metrs_hist!( f::Figure, results :: NamedTuple; row=1, col=1, thumbnail=false )::Axis
    ax = if thumbnail
        Axis(f[row,col])
    else
        Axis(f[row,col]; title="METRs", xlabel="%", ylabel="")
    end
    for i in 1:2 # fixme multiple systems
        # cap the (correct) very high METRs at cliff edges, and infinities
        metr, weight = nonmissing_metrs( results, i; cap=METR_DENSITY_CAP )
        label, colour = if i == 1
            "Before", PRE_COLOUR
        else
            "After", POST_COLOUR
        end
        density!( ax, metr; label, weights=weight, color=colour)
    end
    if ! thumbnail
        axislegend(ax; position = :rt)
    end
    return ax
end

function draw_metrs_hist( results :: NamedTuple; row=1, col=1, thumbnail=false )::Figure
    f = make_default_fig(;thumbnail=thumbnail)
    draw_metrs_hist!( f, results; row=row, col=col, thumbnail=thumbnail )
    f
end


"""
* `results` STBOutput main results dump (incomes individual)
* `summary` STBOutput results summary dump (means, medians)
"""
function draw_summary_graphs(
    settings::Settings,  
    results :: NamedTuple, 
    summary :: NamedTuple )::Figure
    f = make_default_fig(;)
    ax1 = draw_hbai_thumbnail!( f, results, summary;
        title="Income Distribution - Before",
        col = 1,
        row = 1,
        sysno = 1,
        bandwidth=20,
        measure=Symbol(string(settings.ineq_income_measure )),
        colours=PRE_COLOURS)
    ax2 = draw_hbai_thumbnail!( f, results, summary;
        title="Income Distribution - After",
        col = 1,
        row = 2,
        sysno = 2,
        bandwidth=20,
        measure=Symbol(string(settings.ineq_income_measure )),
        colours=POST_COLOURS)
    linkxaxes!( ax1, ax2 )
    linkyaxes!( ax1, ax2 )
    ax3 = draw_deciles_barplot!( f, summary; row=1, col=2, percentages = false )
    if settings.do_marginal_rates 
        ax4 = draw_metrs_hist!( f, results; row=2, col=2 )
    end
    f
end

"""
* `results` STBOutput main results dump (incomes individual)
* `summary` STBOutput results summary dump (means, medians)
"""
function draw_hbai_graphs(
    settings::Settings,
    results :: NamedTuple, 
    summary :: NamedTuple )
    f = make_default_fig(;double_height=true)
    ax1 = draw_hbai_clone!( f, results, summary;
        title="Incomes: Pre",
        subtitle=INEQ_INCOME_MEASURE_STRS[settings.ineq_income_measure ],
        sysno = 1,
        bandwidth=10, # £10 steps - £20 looks prettier but the deciles don't line up so well
        measure=Symbol(string(settings.ineq_income_measure )),
        colours=PRE_COLOURS)
    ax2 = draw_hbai_clone!( f, results, summary;
        title="Incomes: Post",
        subtitle=INEQ_INCOME_MEASURE_STRS[settings.ineq_income_measure ],
        sysno = 2,
        bandwidth=10,
        measure=Symbol(string(settings.ineq_income_measure )),
        colours=POST_COLOURS)
    linkxaxes!( ax1, ax2 )
    linkyaxes!( ax1, ax2 )
    f
end 

function make_rate_bins( 
    colourstr::String, 
    edges::AbstractVector,
	rates::AbstractVector,
    bands::AbstractVector )
    all(rates .<= 1.0) || throw(ArgumentError("tax rates must be fractions, not percentages; got $rates"))
    lr = length(rates)
    lb = length(bands)
    (lr - lb) in 0:1 || throw(ArgumentError("need as many bands as rates, or one fewer; got $lr rates and $lb bands"))
    cbands = deepcopy(bands)
    if lr > lb
        push!( cbands, typemax( eltype( bands )))
        lb = length(cbands)
    end
    nbins = length(edges)-1
    # map of colors based on the tax rate levels and some base colo[u]r
    # NO - rates are often too close together
    # see: https://juliagraphics.github.io/Colors.jl/stable/constructionandconversion/
    # basecolor = parse( Colorant, colourstr )
    # colmap = alphacolor.((basecolor,), rates)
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

function draw_incomes_vs_bands!( 
	f :: Figure;
	rates :: AbstractArray,
	bands :: AbstractArray,
	results :: NamedTuple, 
	title :: AbstractString,
	subtitle :: AbstractString,
	bandwidth=10.0,
	sysno::Int, 
	measure::Symbol, 
	colour :: String ) 
    maxinc = 3000.0
    edges = collect(0:bandwidth:maxinc)
    positive_incs = results.income[sysno][!,measure] .> 0.0
    incs = results.income[sysno][positive_incs,measure]
    weight = results.income[sysno].weight[positive_incs]
    ax = Axis(
        f[sysno,1],
        title=title,
        subtitle=subtitle,
        xlabel="£s pw, in £$(gf0(bandwidth)) bands; shaded bands represent Scottish Income Tax bands. Incomes over £$(gf0(maxinc)) not shown.",
        ylabel="Counts",
        ytickformat = gft)
    ratecols, colourmap = make_rate_bins( colour, edges, rates, bands )
    # incomes over `maxinc` fall outside the last bin, so Makie leaves them out
    hist!( ax,
        incs;
        weights=weight,
        bins=edges,
        color = ratecols )
    # mean and median of all positive taxable incomes, including those off the chart
    mean = StatsBase.mean( incs, StatsBase.Weights( weight ))
    median = StatsBase.median( incs, StatsBase.Weights( weight ))
    vlines!( ax, [mean]; color=:chocolate4, label="Mean £$(gf2(mean))", linestyle=:dash )
    vlines!( ax, [median]; color=:grey16, label="Median £$(gf2(median))", linestyle=:dash )
    axislegend(ax; position=:rt)
    # key to the band shading; colour 1 is skipped in the chart since it's too light
    rate_keys = [PolyElement(color=colourmap[i+1]) for i in eachindex(rates)]
    rate_labels = ["$(gf1(r*100))%" for r in rates]
    axislegend(ax, rate_keys, rate_labels, "Tax rate"; position=:rc)
    xlims!(ax, 0, edges[end])
    return ax, edges[end]
end

function draw_tax_rates(
    f :: Figure;
    rates :: AbstractArray,
	bands :: AbstractArray,
    sysno :: Int,
    endx  :: Number,
    colour  )
    ax = Axis( f[sysno,1], 
        yaxisposition = :right, 
        xticksvisible=false, 
        xlabelvisible=false,
        xticklabelsvisible = false,
        ylabel="Marginal Rate (%)" )
    T = eltype(rates)
    b = T[] #copy(bands) 
    r = T[] # copy(rates) .* 100
    nr = length(rates)
    nb = length(bands)
    if nr == nb
        nb -= 1
    end # skip top band if set to a big number
    band = 0.0
    for i in 1:nr
        push!(b,band)
        if i <= nb
            band = bands[i]
            push!(b,band)
        else
            push!(b,endx)
        end
        push!(r,rates[i])
        push!(r,rates[i])
    end
    r .*= 100
    ylims!(ax, 0, 100)
    lines!(ax, b, r; color=colour, linewidth=3 )
    hidespines!(ax)
    return ax
end

function draw_taxable_graph(
    settings::Settings, 
	results :: NamedTuple, 
    summary :: NamedTuple, 
    systems :: Vector )
	f = make_default_fig(;double_height=true)
    ax1,endb1 = draw_incomes_vs_bands!(
		f;
		rates = systems[1].it.non_savings_rates,
		bands = systems[1].it.non_savings_thresholds,
		results=results, 
		title="Distribution of Scottish Non-Savings Taxable Income", 
		subtitle="Pre System", 
		sysno=1, 
		measure=:it_non_savings_taxable, 
		colour="Blues" )
	ax1a = draw_tax_rates(
        f;
        rates = systems[1].it.non_savings_rates,
		bands = systems[1].it.non_savings_thresholds,
        sysno = 1,
        endx  = endb1,
        colour = :darkblue )	
	ax2, endb2 = draw_incomes_vs_bands!(
		f;
		rates = systems[2].it.non_savings_rates,
		bands = systems[2].it.non_savings_thresholds,
		results=results, 
		title="", 
		subtitle="Post System", 
		sysno=2, 
		measure=:it_non_savings_taxable, 
		colour="Oranges" )
	ax2a = draw_tax_rates(
        f;
        rates = systems[2].it.non_savings_rates,
		bands = systems[2].it.non_savings_thresholds,
        sysno = 2,
        endx  = endb2,
        colour = :orange4 )	
	linkxaxes!( ax1, ax2 )
	linkxaxes!( ax1, ax1a )
	linkxaxes!( ax2, ax2a )
	linkyaxes!( ax1, ax2 )
    return f
end


"""
Label offsets for the budget constraint points, alternately below and above
the point, so neighbouring labels don't overlap.
"""
label_offsets( n :: Integer ) = [isodd(i) ? (0,-10) : (0,10) for i in 1:n]

function draw_bc( settings::Settings, title :: String, df1 :: DataFrame, df2 :: DataFrame; thumbnail=false )::Figure
    f = make_default_fig(;square=true, thumbnail=thumbnail )
    nrows1 = size(df1,1)
    nrows2 = size(df2,1)
    xmax = max( maximum(df1.gross), maximum(df2.gross))*1.1
    ymax = max( maximum(df1.net), maximum(df2.net))*1.1
    ymin = min( minimum(df1.net), minimum(df2.net))
    ax, linewidth = if thumbnail
        Axis(f[1,1]),
        4
    else
        Axis(f[1,1]; xlabel="Earnings £s pw",
        ylabel=TARGET_BC_INCOMES_STRS[settings.target_bc_income]*" £s pw",
        title=title),
        2
    end
    ylims!( ax, 0, ymax )
    xlims!( ax, -10, xmax )
    # diagonal gross=net
    lines!( ax, [0,xmax], [0, ymax]; color=:lightgrey)
    # bc pre lines
    lines!( ax, df1.gross, df1.net, color=PRE_COLOUR_BOLD, label="Pre", linewidth=linewidth   )
    scatter!( ax, df1.gross, df1.net, markersize=5, color=PRE_COLOUR_BOLD)
    # bc post lines
    lines!( ax, df2.gross, df2.net; color=POST_COLOUR_BOLD, label="Post", linewidth=linewidth )
    scatter!( ax, df2.gross, df2.net, markersize=5, color=POST_COLOUR_BOLD  )
    #  labels
    if ! thumbnail
        scatter!( ax, df1.gross, df1.net; marker=df1.char_labels, marker_offset=label_offsets(nrows1), markersize=15, color=PRE_COLOUR_BOLD,  )
        scatter!( ax, df2.gross, df2.net; marker=df2.char_labels, marker_offset=label_offsets(nrows2), markersize=15, color=POST_COLOUR_BOLD )
    end
    if ! thumbnail
        axislegend(ax; position = :rc)
    end
    f
end



function draw_lorenz_curve!( f::Figure, popshare::AbstractVector, incshare_pre::AbstractVector, incshare_post::AbstractVector; row=1, col=1, thumbnail=false )::Axis
    ax, linewidth, labels = if thumbnail
        Axis(f[row,col]),
        4,
        [nothing,nothing]
    else
        Axis(f[row,col]; title="Lorenz Curve", xlabel="Population Share", ylabel="Income Share"),
        2,
        ["Pre", "Post"]
    end
    ps = copy(popshare)
    ispre = copy(incshare_pre)
    ispost = copy(incshare_post)
    insert!(ps,1,0)
    insert!(ispre,1,0)
    insert!(ispost,1,0)
    lines!(ax, ps, ispre; label=labels[1], color=PRE_COLOUR_BOLD, linewidth = linewidth)
    lines!(ax,ps,ispost; label=labels[2], color=POST_COLOUR_BOLD, linewidth = linewidth)
    lines!(ax,[0,1],[0,1]; color=:grey, linewidth=linewidth)
    if ! thumbnail
        axislegend(ax; position = :rc)
    end
    ax
end

function draw_lorenz_curve( popshare::AbstractVector, incshare_pre::AbstractVector, incshare_post::AbstractVector; row=1, col=1, thumbnail=false )
    f = make_default_fig(;thumbnail=thumbnail)
    draw_lorenz_curve!( f, popshare, incshare_pre, incshare_post; row, col, thumbnail )
    return f
end

function draw_summary_graphs_v2( settings::Settings, data::NamedTuple, summary :: NamedTuple )::Figure
    f = make_default_fig(;)
    ax1 = draw_lorenz_curve!( f,
        summary.quantiles[1][:,1], summary.quantiles[1][:,2], summary.quantiles[2][:,2] )
    ax2 = draw_deciles_barplot!( f, summary; row=1, col=2 )
    measure = Symbol(string(settings.ineq_income_measure ))
    ax3 = Axis(f[2,1]; title="Income Distribution", xlabel="£s pw", ylabel="")
    density!( ax3, data.indiv[1][!,measure];
        weights=data.indiv[1].weight, label="Before", color=PRE_COLOUR )
    density!( ax3, data.indiv[2][!,measure];
        weights=data.indiv[2].weight, label="After", color=POST_COLOUR )
    if settings.do_marginal_rates
        draw_metrs_hist!( f, data; row=2, col=2 )
    end
    f
end

function fig_to_svg_string( f::Figure)::AbstractString
    buf = IOBuffer()
    lock(RENDER_LOCK) do
        show(buf, MIME"image/svg+xml"(), f)
    end
    return String(take!(buf))
end

"""
The graphs `construct_images` makes, with the call that draws each one.
"""
const AVAILABLE_GRAPHS = OrderedDict([
        :summary_graphs => "draw_summary_graphs( settings, results, summary )",
        :summary_graphs_v2 => "draw_summary_graphs_v2( settings, results, summary )",
        :taxable_graph => "draw_taxable_graph( settings, results, summary, sys )",
        :hbai => "draw_hbai_graphs( settings, results, summary )",
        :lorenz_curve => "draw_lorenz_curve( summary.quantiles[1][:,1], summary.quantiles[1][:,2], summary.quantiles[2][:,2]; thumbnail=false )",
        :lorenz_curve_thumb => "draw_lorenz_curve( summary.quantiles[1][:,1], summary.quantiles[1][:,2], summary.quantiles[2][:,2]; thumbnail=true )",
        :deciles => "draw_deciles_barplot( summary; thumbnail=false )",
        :deciles_thumb => "draw_deciles_barplot( summary; thumbnail=true )",
        :metrs => "draw_metrs( settings, results )",
        :metrs2 => "draw_metrs2( settings, results )",
        :metrs_hist => "draw_metrs_hist( results; thumbnail=false )",
        :metrs_hist_thumb => "draw_metrs_hist( results; thumbnail=true )"])

"""
A Named Tuple with all the graphical outputs (except the budget constraints).
"""
function construct_images( settings::Settings, results::NamedTuple, summary::NamedTuple, sys::Vector )::NamedTuple
    return (;
        summary_graphs = OneEntry(
            draw_summary_graphs( settings, results, summary ),
            "4 quadrant summary graph",
            ["svg", "png"] ),
        summary_graphs_v2 = OneEntry(
            draw_summary_graphs_v2( settings, results, summary ),
            "4 quadrant summary graph, 2nd version",
            ["svg", "png"] ),
        taxable_graph = OneEntry(
            draw_taxable_graph( settings, results, summary, sys ),
            "Graph showing taxable income in bands against marginal tax rates",
            ["svg", "png"] ),
        hbai = OneEntry(
            draw_hbai_graphs( settings, results, summary ),
            "Comparison graphs of equivalised income in bands, similar to DWP's HBAI report graph",
            ["svg", "png"] ),
        lorenz_curve = OneEntry(
            draw_lorenz_curve( summary.quantiles[1][:,1], summary.quantiles[1][:,2], summary.quantiles[2][:,2]; thumbnail=false ),
            "Pre- and Post- Lorenz Curve",
            ["svg", "png"] ),
        lorenz_curve_thumb = OneEntry(
            draw_lorenz_curve( summary.quantiles[1][:,1], summary.quantiles[1][:,2], summary.quantiles[2][:,2]; thumbnail=true ),
            "Pre- and Post- Lorenz Curve (thumbnail)",
            ["svg", "png"] ),
        deciles = OneEntry(
            draw_deciles_barplot( summary; thumbnail=false ),
            "Average Gains and Losses by Eq, Income Decile",
            ["svg", "png"] ),
        deciles_thumb = OneEntry(
            draw_deciles_barplot( summary; thumbnail=true ),
            "Average Gains and Losses by Eq, Income Decile, thumbnail version",
            ["svg", "png"] ),
        metrs_hist =  OneEntry(
            draw_metrs_hist( results; thumbnail=false ),
            "Density Plot of pre- and post- Marginal Effective Tax Rates (METRs)",
            ["svg", "png"] ),
        metrs = OneEntry(
            draw_metrs( settings, results ),
            "pre- and post- Marginal Effective Tax Rates (METRs) in 2% intervals, 2 graph version",
            ["svg", "png"] ),
        metrs2 = OneEntry(
            draw_metrs2( settings, results ),
            "pre- and post- Marginal Effective Tax Rates (METRs) in 1% intervals, on one graph",
            ["svg", "png"] ),
        metrs_hist_thumb = OneEntry(
            draw_metrs_hist( results; thumbnail=true ),
            "Density Plot of pre- and post- Marginal Effective Tax Rates (METRs), thumbnail version",
            ["svg", "png"] ))
end

"""
Save every figure in `figs` (from `construct_images`) to `dir` as `<name>.<ext>`.
"""
function dump_images( dir::String, figs :: NamedTuple; ext="svg" )
    for (k,v) in pairs( figs )
        fname = joinpath( dir, "$(k).$(ext)")
        lock(RENDER_LOCK) do
            save( fname, v.data)
        end
    end
end
