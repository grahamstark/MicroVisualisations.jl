#=
ScotBen output -> Generic chart types, and the graphs made from a run.
Nothing here draws: `Generic.render` does that.
=#

"Incomes above this (£pw) are left out of the income histograms."
const HBAI_MAX_INCOME = 2200.0

"Taxable incomes above this (£pw) are left out of the taxable income histograms."
const TAXABLE_MAX_INCOME = 3000.0

"METRs at or above this (%) are left out of the METR histograms."
const METR_HIST_MAX = 120.0

"METRs above this (%) are capped here in the METR density plots."
const METR_DENSITY_CAP = 200.0

"`settings.ineq_income_measure` as a column name."
income_measure( settings::Settings ) = Symbol( string( settings.ineq_income_measure ))

prepost( sysno ) = sysno == 1 ? "Pre" : "Post"

"""
The non-missing METRs (as `Float64`, so `median` etc. work) and their
weights for system `sysno`. METRs are missing for children, pensioners and so
on. Values are clamped to `[floor, cap]`.
"""
function nonmissing_metrs( results :: NamedTuple, sysno :: Int; floor=-Inf, cap=Inf )::Tuple
    ind = results.indiv[sysno]
    keep = .! ismissing.( ind.metr )
    metr = clamp.( Float64.( ind.metr[keep] ), floor, cap )
    return metr, Float64.( ind.weight[keep] )
end

"""
Histogram of household incomes for system `sysno`, in bands of `bandwidth`,
shaded by decile, with lines at the mean, median and 60% of the median, in
the style of fig 5 of DWP's HBAI report. Negative incomes are counted in the
first band; incomes over `HBAI_MAX_INCOME` are left out.

`thumbnail` gives the small version: no labels, legend or y tick labels.
"""
function hbai_chart( o :: RunOutput, sysno :: Int; bandwidth, colours, title, thumbnail=false )::HistogramChart
    measure = income_measure( o.settings )
    edges = collect( 0:bandwidth:HBAI_MAX_INCOME )
    hh = o.results.hh[sysno]
    incs = max.( 0.0, hh[!,measure] ) # negatives into the 1st band
    counts = Generic.weighted_bins( incs, hh.weighted_people, edges )
    shading = Generic.alternating_shading( colours, edges, o.summary.deciles[sysno][:,3] )
    ih = o.summary.income_hists[sysno] # this holds means & medians
    povline = ih.median*0.6
    reflines = [
        RefLine( "Mean £$(gf2(ih.mean))", ih.mean; colour=:chocolate4 ),
        RefLine( "Median £$(gf2(ih.median))", ih.median; colour=:grey16 ),
        RefLine( "60% of median £$(gf2(povline))", povline; colour=:olivedrab4 )]
    return if thumbnail
        HistogramChart(; series=[HistSeries( edges, counts, shading )], reflines,
            title, legend=false, yticklabels=false )
    else
        HistogramChart(; series=[HistSeries( edges, counts, shading )], reflines,
            title,
            subtitle=INEQ_INCOME_MEASURE_STRS[o.settings.ineq_income_measure],
            xlabel="£s pw, in £$(gf0(bandwidth)) bands; shaded bands represent deciles. Negative incomes shown at £0; incomes over £$(gf0(HBAI_MAX_INCOME)) not shown.",
            ylabel="Counts" )
    end
end

"METR histogram for system `sysno`, with lines at the mean and median."
function metr_series( o :: RunOutput, sysno :: Int, bandwidth )
    edges = collect( 0:bandwidth:METR_HIST_MAX )
    metr, weight = nonmissing_metrs( o.results, sysno; floor=0.0 )
    counts = Generic.weighted_bins( metr, weight, edges )
    mean_metr = o.summary.metrs[sysno].mean
    med_metr = o.summary.metrs[sysno].median 
    return edges, counts, mean_metr, med_metr
end

metr_xlabel( bandwidth ) = "Marginal Effective Tax Rates (METRS) (%) in $(bandwidth)% bands. Negative METRs shown at 0%; METRs of $(gf0(METR_HIST_MAX))% or more not shown."

"Pre and post METRs as two charts, one above the other."
function metrs_grid( o :: RunOutput; bandwidth=2 )::ChartGrid
    panels = map( 1:2 ) do sysno
        edges, counts, mmean, mmedian = metr_series( o, sysno, bandwidth )
        HistogramChart(;
            series=[HistSeries( edges, counts, sysno == 1 ? PRE_COLOUR : POST_COLOUR )],
            reflines=[
                RefLine( "Mean $(gf2(mmean))%", mmean; colour=:chocolate4 ),
                RefLine( "Median $(gf2(mmedian))%", mmedian; colour=:grey16 )],
            title="METRs: $(prepost(sysno))",
            xlabel=metr_xlabel( bandwidth ),
            ylabel="Counts" )
    end
    return ChartGrid( reshape( panels, 2, 1 ); shape=:double_height, linkx=[[(1,1),(2,1)]], linky=[[(1,1),(2,1)]] )
end

"Pre and post METRs on one chart."
function metrs2_grid( o :: RunOutput; bandwidth=1 )::ChartGrid
    series = HistSeries[]
    reflines = RefLine[]
    for sysno in 1:2
        edges, counts, mmean, mmedian = metr_series( o, sysno, bandwidth )
        pp = prepost( sysno )
        colour, bold = sysno == 1 ? (PRE_COLOUR, PRE_COLOUR_BOLD) : (POST_COLOUR, POST_COLOUR_BOLD)
        push!( series, HistSeries( edges, counts, colour; label="METRs - $pp" ))
        push!( reflines, RefLine( "Mean - $pp: $(gf2(mmean))%", mmean; colour=bold, linestyle=:solid ))
        push!( reflines, RefLine( "Median - $pp: $(gf2(mmedian))%", mmedian; colour=bold, linestyle=:dot ))
    end
    return ChartGrid( HistogramChart(; series, reflines, title="METRs", xlabel=metr_xlabel( bandwidth ), ylabel="Counts" ))
end

"Density plot of pre and post METRs, very high ones capped."
function metrs_density( o :: RunOutput; thumbnail=false )::DensityChart
    series = map( 1:2 ) do sysno
        # cap the (correct) very high METRs at cliff edges, and infinities
        metr, weight = nonmissing_metrs( o.results, sysno; cap=METR_DENSITY_CAP )
        DensitySeries( metr, weight, sysno == 1 ? "Before" : "After", sysno == 1 ? PRE_COLOUR : POST_COLOUR )
    end
    return thumbnail ? DensityChart(; series, legend=false ) :
        DensityChart(; series, title="METRs", xlabel="%" )
end

"""
Each working-age person's METR before and after, with their weight and
their income decile before the change. Only people with a METR in both
systems are included, and, as in ScotBen's own METR means, not those at a
cliff edge (a METR of `METR_DENSITY_CAP` or more, either way) in either.
"""
function paired_metrs( o :: RunOutput )::NamedTuple
    i1, i2 = o.results.indiv[1], o.results.indiv[2]
    i1.pid == i2.pid || throw(ArgumentError("the pre and post individual frames aren't in the same order"))
    keep = .!ismissing.( i1.metr ) .& .!ismissing.( i2.metr )
    keep[keep] .&= (abs.( i1.metr[keep] ) .< METR_DENSITY_CAP) .& (abs.( i2.metr[keep] ) .< METR_DENSITY_CAP)
    return (;
        pre = Float64.( i1.metr[keep] ),
        post = Float64.( i2.metr[keep] ),
        weight = Float64.( i1.weight[keep] ),
        decile = i1.decile[keep] )
end

"Mean METR by income decile (from before the change), before and after."
function metrs_by_decile_chart( o :: RunOutput )::GroupedBarChart
    p = paired_metrs( o )
    decs = 1:10
    function mean_by( m, d )
        in_d = p.decile .== d
        any( in_d ) || throw(ArgumentError("no working-age people with METRs in decile $d"))
        return mean( m[in_d], Weights( p.weight[in_d] ))
    end
    return GroupedBarChart(;
        categories = string.( decs ),
        series = [[mean_by( p.pre, d ) for d in decs], [mean_by( p.post, d ) for d in decs]],
        labels = ["Before", "After"],
        colours = [PRE_COLOUR_BOLD, POST_COLOUR_BOLD],
        title = "Mean Marginal Effective Tax Rate by Income Decile",
        subtitle = "Working-age people; deciles of equivalised income before the change",
        xlabel = "Decile",
        ylabel = "Mean METR (%)" )
end

"A change in METR smaller than this (percentage points) counts as no change."
const METR_CHANGE_TOL = 1.0

"Changes in METR beyond ± this (percentage points) go in the end bars."
const METR_CHANGE_MAX = 50.0

"""
Histogram of each working-age person's change in METR, in 2-point bands
centred on zero: red where it rose, grey within `METR_CHANGE_TOL` points,
green where it fell. The key gives the numbers of people in each group.
"""
function metrs_change_chart( o :: RunOutput )::HistogramChart
    p = paired_metrs( o )
    Δ = p.post .- p.pre
    # bands centred on 0, so the middle bar is "about the same"
    edges = collect( -(METR_CHANGE_MAX+1):2:(METR_CHANGE_MAX+1) )
    top = METR_CHANGE_MAX + 1 - 1e-6
    counts = Generic.weighted_bins( clamp.( Δ, -top, top ), p.weight, edges )
    up = sum( p.weight[Δ .>= METR_CHANGE_TOL] )
    down = sum( p.weight[Δ .< -METR_CHANGE_TOL] ) # as the bars: [-1,1) is grey
    same = sum( p.weight ) - up - down
    worse, same_col, better = (:firebrick, 0.7), (:grey60, 0.7), (:seagreen, 0.7)
    centres = (edges[1:end-1] .+ edges[2:end]) ./ 2
    colours = [c > 0 ? worse : c < 0 ? better : same_col for c in centres]
    mil( v ) = gf1( v / 1e6 ) * "m"
    meanΔ = mean( Δ, Weights( p.weight ))
    return HistogramChart(;
        series = [HistSeries( edges, counts, colours )],
        reflines = [RefLine( "Average change $(gf1(meanΔ)) points", meanΔ; colour=:black )],
        key = Pair{String,Any}[
            "Higher: $(mil(up)) people" => worse,
            "About the same: $(mil(same))" => same_col,
            "Lower: $(mil(down))" => better],
        key_title = "METR after the change",
        title = "Change in Marginal Effective Tax Rates",
        subtitle = "Working-age people; after minus before, in 2-point bands. Changes beyond ±$(gf0(METR_CHANGE_MAX)) points are in the end bars",
        xlabel = "Change in METR (percentage points)",
        ylabel = "People",
        xticks = collect( -METR_CHANGE_MAX:10:METR_CHANGE_MAX ))
end

"Change in mean income by decile, in £pw or %."
function deciles_chart( summary :: NamedTuple; percentages=false, thumbnail=false )::BarChart
    d1 = summary.deciles[1][:, 4]
    d2 = summary.deciles[2][:, 4]
    dch, ylabel = percentages ? (100.0 .* (d2 .- d1) ./ d1, "% Change") : (d2 .- d1, "Change in £s per week")
    return thumbnail ? BarChart(; values=dch ) :
        BarChart(; values=dch, title="Income Changes By Decile", ylabel, xlabel="Decile" )
end

function lorenz_chart( summary :: NamedTuple; thumbnail=false )::LorenzChart
    q1, q2 = summary.quantiles[1], summary.quantiles[2]
    return thumbnail ?
        LorenzChart(; popshare=q1[:,1], pre=q1[:,2], post=q2[:,2], title="", legend=false, linewidth=4 ) :
        LorenzChart(; popshare=q1[:,1], pre=q1[:,2], post=q2[:,2] )
end

"Density plot of incomes before and after."
function income_density( o :: RunOutput )::DensityChart
    measure = income_measure( o.settings )
    series = [DensitySeries(
        Float64.( o.results.indiv[sysno][!,measure] ),
        Float64.( o.results.indiv[sysno].weight ),
        sysno == 1 ? "Before" : "After",
        sysno == 1 ? PRE_COLOUR : POST_COLOUR ) for sysno in 1:2]
    return DensityChart(; series, title="Income Distribution", xlabel="£s pw", legend=false )
end

"4 quadrants: small income histograms before and after, decile changes, and METRs if the run has them."
function summary_grid( o :: RunOutput )::ChartGrid
    hbai(sysno) = hbai_chart( o, sysno; bandwidth=20,
        colours=(sysno == 1 ? PRE_COLOURS : POST_COLOURS),
        title="Income Distribution - $(sysno == 1 ? "Before" : "After")", thumbnail=true )
    metrs = REQUIREMENTS[:metrs][1]( o ) ? metrs_density( o ) : nothing
    panels = [hbai(1) deciles_chart( o.summary ); hbai(2) metrs]
    return ChartGrid( panels; linkx=[[(1,1),(2,1)]], linky=[[(1,1),(2,1)]] )
end

"4 quadrants: Lorenz curves, decile changes, income densities, and METRs if the run has them."
function summary_grid_v2( o :: RunOutput )::ChartGrid
    metrs = REQUIREMENTS[:metrs][1]( o ) ? metrs_density( o ) : nothing
    panels = [lorenz_chart( o.summary ) deciles_chart( o.summary ); income_density( o ) metrs]
    return ChartGrid( panels )
end

"Income histograms before and after, HBAI style."
function hbai_grid( o :: RunOutput )::ChartGrid
    panels = [hbai_chart( o, sysno; bandwidth=10, # £10 steps - £20 looks prettier but the deciles don't line up so well
            colours=(sysno == 1 ? PRE_COLOURS : POST_COLOURS), title="Incomes: $(prepost(sysno))" ) for sysno in 1:2]
    return ChartGrid( reshape( panels, 2, 1 ); shape=:double_height, linkx=[[(1,1),(2,1)]], linky=[[(1,1),(2,1)]] )
end

"""
Taxable non-savings income in £10 bands, shaded by the system's Scottish
income tax bands, with the rate schedule on a right-hand axis.
"""
function taxable_chart( o :: RunOutput, sysno :: Int; bandwidth=10.0 )::HistogramChart
    it = o.systems[sysno].it
    rates, bands = it.non_savings_rates, it.non_savings_thresholds
    colourmap, linecolour, title = sysno == 1 ?
        ("Blues", :darkblue, "Distribution of Scottish Non-Savings Taxable Income") :
        ("Oranges", :orange4, "")
    edges = collect( 0:bandwidth:TAXABLE_MAX_INCOME )
    inc = o.results.income[sysno]
    positive = inc.it_non_savings_taxable .> 0.0
    incs = Float64.( inc.it_non_savings_taxable[positive] )
    weight = Float64.( inc.weight[positive] )
    shading, colmap = Generic.rate_shading( colourmap, edges, rates, bands )
    # mean and median of all positive taxable incomes, including those off the chart
    m = mean( incs, Weights( weight ))
    md = median( incs, Weights( weight ))
    return HistogramChart(;
        series=[HistSeries( edges, Generic.weighted_bins( incs, weight, edges ), shading )],
        reflines=[RefLine( "Mean £$(gf2(m))", m; colour=:chocolate4 ), RefLine( "Median £$(gf2(md))", md; colour=:grey16 )],
        # key to the band shading; colour 1 is skipped in the chart since it's too light
        key=Pair{String,Any}["$(gf1(r*100))%" => colmap[i+1] for (i,r) in enumerate( rates )],
        key_title="Tax rate",
        overlay=Generic.rate_schedule( rates, bands, edges[end]; colour=linecolour ),
        title,
        subtitle="$(prepost(sysno)) System",
        xlabel="£s pw, in £$(gf0(bandwidth)) bands; shaded bands represent Scottish Income Tax bands. Incomes over £$(gf0(TAXABLE_MAX_INCOME)) not shown.",
        ylabel="Counts",
        xmax=edges[end] )
end

function taxable_grid( o :: RunOutput )::ChartGrid
    panels = reshape( [taxable_chart( o, 1 ), taxable_chart( o, 2 )], 2, 1 )
    return ChartGrid( panels; shape=:double_height, linkx=[[(1,1),(2,1)]], linky=[[(1,1),(2,1)]] )
end

"""
Every graph, with what it needs from the run and how its data is made.
"""
const GRAPHS = OrderedDict{Symbol,ItemSpec}(
    :summary_graphs => ItemSpec( "4 quadrant summary graph", [:results], summary_grid ),
    :summary_graphs_v2 => ItemSpec( "4 quadrant summary graph, 2nd version", [:results], summary_grid_v2 ),
    :taxable_graph => ItemSpec( "Graph showing taxable income in bands against marginal tax rates", [:results, :systems], taxable_grid ),
    :hbai => ItemSpec( "Comparison graphs of equivalised income in bands, similar to DWP's HBAI report graph", [:results], hbai_grid ),
    :lorenz_curve => ItemSpec( "Pre- and Post- Lorenz Curve", Symbol[],
        o -> ChartGrid( lorenz_chart( o.summary ))),
    :lorenz_curve_thumb => ItemSpec( "Pre- and Post- Lorenz Curve (thumbnail)", Symbol[],
        o -> ChartGrid( lorenz_chart( o.summary; thumbnail=true ); thumbnail=true )),
    :deciles => ItemSpec( "Average Gains and Losses by Eq, Income Decile", Symbol[],
        o -> ChartGrid( deciles_chart( o.summary ))),
    :deciles_thumb => ItemSpec( "Average Gains and Losses by Eq, Income Decile, thumbnail version", Symbol[],
        o -> ChartGrid( deciles_chart( o.summary; thumbnail=true ); thumbnail=true )),
    :metrs => ItemSpec( "pre- and post- Marginal Effective Tax Rates (METRs) in 2% intervals, 2 graph version", [:results, :metrs], metrs_grid ),
    :metrs2 => ItemSpec( "pre- and post- Marginal Effective Tax Rates (METRs) in 1% intervals, on one graph", [:results, :metrs], metrs2_grid ),
    :metrs_hist => ItemSpec( "Density Plot of pre- and post- Marginal Effective Tax Rates (METRs)", [:results, :metrs],
        o -> ChartGrid( metrs_density( o ))),
    :metrs_by_decile => ItemSpec( "Mean Marginal Effective Tax Rates (METRs) by income decile, before and after", [:results, :metrs],
        o -> ChartGrid( metrs_by_decile_chart( o ))),
    :metrs_change => ItemSpec( "Histogram of each person's change in Marginal Effective Tax Rate (METR)", [:results, :metrs],
        o -> ChartGrid( metrs_change_chart( o ))),
    :metrs_hist_thumb => ItemSpec( "Density Plot of pre- and post- Marginal Effective Tax Rates (METRs), thumbnail version", [:results, :metrs],
        o -> ChartGrid( metrs_density( o; thumbnail=true ); thumbnail=true )))

"""
Every graph `construct_images` can make, with a description. Which of them
are made depends on the run: see `available_graphs`.
"""
const AVAILABLE_GRAPHS = OrderedDict( k => s.description for (k,s) in GRAPHS )

"""
    available_graphs( settings, results, summary, sys=nothing )::Vector{Symbol}

The graphs that can be made from this run.
"""
available_graphs( settings::Settings, results, summary::NamedTuple, sys=nothing ) =
    available_items( GRAPHS, RunOutput( settings, results, summary, sys ))

"""
    construct_chart_data( settings, results, summary, sys=nothing; which=nothing )::NamedTuple

The data for each graph, as `Generic.ChartGrid`s, before drawing.
See `construct_images`.
"""
function construct_chart_data( settings::Settings, results, summary::NamedTuple, sys=nothing; which=nothing )::NamedTuple
    o = RunOutput( settings, results, summary, sys )
    ks = select_items( GRAPHS, o, which )
    return named_map( k -> GRAPHS[k].build( o ), ks )
end

"""
    construct_images( settings, results, summary, sys=nothing; which=nothing )::NamedTuple

A NamedTuple of `OneEntry`, one per graph, each holding a Makie `Figure`.
The budget constraints aren't included: see `draw_bc`.

With `which = nothing`, every graph this run can make: for example, there are
no METR graphs unless the run computed marginal rates, no taxable income graph
unless `sys` holds the two systems, and only the Lorenz curve and decile
graphs if `results` is `nothing`. `available_graphs` lists what will be made.

With `which` a list of graph names (keys of `AVAILABLE_GRAPHS`), exactly those
graphs, in that order; this throws if any of them can't be made from this run.
"""
function construct_images( settings::Settings, results, summary::NamedTuple, sys=nothing; which=nothing )::NamedTuple
    data = construct_chart_data( settings, results, summary, sys; which )
    return named_map( keys( data )) do k
        OneEntry( render( data[k] ), GRAPHS[k].description, ["svg", "png"] )
    end
end

"""
Budget constraints before and after (from `BCCalcs.makebc`, with `mr` in %)
as a Makie `Figure`.
"""
function draw_bc( settings::Settings, title :: String, df1 :: DataFrame, df2 :: DataFrame; thumbnail=false )::Figure
    series(df, label, colour) = XYSeries( df.gross, df.net, BCCalcs.get_char_labels( size(df,1) ), label, colour )
    chart = BudgetConstraintChart(;
        pre = series( df1, "Pre", PRE_COLOUR_BOLD ),
        post = series( df2, "Post", POST_COLOUR_BOLD ),
        title = thumbnail ? "" : title,
        xlabel = thumbnail ? "" : "Earnings £s pw",
        ylabel = thumbnail ? "" : TARGET_BC_INCOMES_STRS[settings.target_bc_income]*" £s pw",
        point_labels = ! thumbnail,
        legend = ! thumbnail,
        linewidth = thumbnail ? 4 : 2 )
    return render( ChartGrid( chart; shape=:square, thumbnail ))
end
