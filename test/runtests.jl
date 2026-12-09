#
# The "generic" testsets need no model. The rest need the ScotBen data in
# /mnt/data/ScotBen: they run the model once (base and a flat-tax/UBI reform),
# then build every table and graph.
#
using CairoMakie
using DataFrames
using Dates
using Observables
using Random
using Test

import MicroVisualisations as mv
const G = mv.Generic

@testset "generic: no model" begin
    # the generic layer must not depend on ScotBen
    @test ! isdefined( G, :ScottishTaxBenefitModel )
    # a change from zero has no % change
    f = G.format_and_class_full( pre=0.0, post=5.0, up_is_good=true )
    @test f.pct_change_str == "n/a"
    @test f.arrow == "positive_strong"
    @test G.rgbstr( "#ffffff" ) == "rgb( 100%, 100%, 100%)"
    @test G.label_offsets( 151 ) |> length == 151
    # shading when the top income is below the last histogram bin
    @test length( G.alternating_shading( G.PRE_COLOURS, collect(0:10:2200), collect(100.0:100:1000))) == 220
    # values on the last edge aren't counted, as with Makie's hist
    @test G.weighted_bins( [5.0, 2200, 2200, 3000], ones(4), 0:10:2200 ) |> sum == 1

    # comparison tables: lengths must match; dropping rows keeps the colours lined up
    @test_throws DimensionMismatch G.ComparisonTable( ["a","b"], [1.0], [2.0, 3.0] )
    @test_throws ArgumentError G.ComparisonTable( ["a"], [1.0], [2.0]; up_is_good=[2] )
    t = G.drop_zero_rows( G.ComparisonTable( ["tax", "nothing", "benefits"], [10.0, 0, 5], [12.0, 0, 6]; up_is_good=[1, 1, -1] ))
    @test t.items == ["tax", "benefits"]
    @test t.up_is_good == [1, -1]
    html = G.render( t, G.MV_HTML())
    # tax up is good (green); benefits up is bad (red)
    @test occursin( r"darkgreen[^<]*>\+2", html )
    @test occursin( r"darkred[^<]*>\+1", html )
    @test occursin( "olive", G.render( t, G.MV_TYPST()))
    @test occursin( "raise", G.render( G.OverallCost( 100.0 ), G.MV_HTML()))
    @test_throws ArgumentError G.TransitionTable( DataFrame( a=["x","y"], b=[1,2] ))
    @test G.available_typst( ["a"] ) == "#let available = (\"a\",)\n"
    @test G.available_typst( String[] ) == "#let available = ()\n"

    # charts from plain data, built and drawn in parallel
    edges = collect( 0.0:10:100 )
    hist = G.HistogramChart(;
        series=[G.HistSeries( edges, rand( 10 ), G.alternating_shading( G.PRE_COLOURS, edges, [30.0, 60.0, 100.0] ))],
        reflines=[G.RefLine( "Mean", 50.0 )],
        key=Pair{String,Any}["20%" => :blue],
        overlay=G.rate_schedule( [0.2, 0.4], [50.0], 100.0 ),
        title="test" )
    lorenz = G.LorenzChart(; popshare=collect(0.1:0.1:1), pre=collect(0.1:0.1:1).^2, post=collect(0.1:0.1:1).^1.5 )
    grid = G.ChartGrid( [hist lorenz; G.BarChart(; values=randn(10)) nothing]; linkx=[[(1,1),(2,1)]] )
    svgs = fetch.([Threads.@spawn G.fig_to_svg_string( G.render( grid )) for _ in 1:4])
    @test all( s -> occursin( "<svg", s ), svgs )
    @test_throws ArgumentError G.ChartGrid( [hist nothing]; linkx=[[(1,1),(1,2)]] )
    @test_throws DimensionMismatch G.HistSeries( edges, rand(5), :red )
    gb = G.GroupedBarChart(; categories=["1","2","3"], series=[[1.0,2,3],[2.0,3,1]],
        labels=["Before","After"], colours=[:blue,:orange] )
    @test G.render( gb ) isa Figure
    @test_throws DimensionMismatch G.GroupedBarChart(; categories=["1","2"], series=[[1.0,2,3]],
        labels=["Before"], colours=[:blue] )
end

using ScottishTaxBenefitModel

using .BCCalcs
using .DataStore
using .Definitions
using .ExampleHelpers
using .ExampleHouseholdGetter
using .FRSHouseholdGetter: initialise, get_household, get_num_households
using .ModelHousehold
using .Monitor
using .Results
using .RunSettings
using .Runner
using .STBOutput
using .STBParameters
using .Utils

DataStore.use_local_data( "/mnt/data/ScotBen/artifacts-new-incomes" )

include( "runner-functions.jl")

summary, results, settings, sys = do_dummy_run()

@testset "tables" begin
    # the formatters must not change the summary or budget constraint data
    before_gl = deepcopy( summary.gain_lose[2] )
    before_sfc = deepcopy( results.behavioural_results[2] )
    html_tabs = mv.construct_tables( settings, results, summary, mv.MV_HTML())
    typst_tabs = mv.construct_tables( settings, results, summary, mv.MV_TYPST())
    @test isequal( summary.gain_lose[2].ten_gl, before_gl.ten_gl )
    @test isequal( summary.gain_lose[2].dec_gl, before_gl.dec_gl )
    @test isequal( results.behavioural_results[2], before_sfc )
    # this run has everything, so every table is made, in order
    @test collect( keys( html_tabs )) == collect( keys( mv.AVAILABLE_TABLES ))
    for tabs in (html_tabs, typst_tabs), (k,v) in pairs( tabs )
        @test v.data isa AbstractString
        @test ! isempty( v.data )
    end
    # the measures on the positive subset are footnoted
    @test occursin( "positive income in every run", html_tabs.poverty_summary.data )
    @test occursin( "positive income in every run", typst_tabs.inequality_summary.data )
    @test occursin( "Watts†", html_tabs.poverty_summary.data )
    # detailed costs are picked by column name; wages are always there
    @test occursin( ">Wages<", html_tabs.detailed_costs.data )
    # run settings show the poverty line when it is set by hand
    s2 = deepcopy( settings )
    s2.poverty_line_source = pl_from_settings
    s2.poverty_line = 345.67
    @test occursin( "Poverty Line Set to : £345.67 pw", mv.format_run_settings_summary( s2, mv.MV_HTML()))
    # asking for some tables makes just those
    some = mv.construct_tables( settings, results, summary, mv.MV_HTML(); which=[:costs_table, :ten_gl] )
    @test collect( keys( some )) == [:costs_table, :ten_gl]
    @test_throws ArgumentError mv.construct_tables( settings, results, summary, mv.MV_HTML(); which=[:no_such_table] )
    # headline numbers, with and without METRs
    h = summary.headline_figures[2]
    @test mv.format_headline_numbers( h ).median_metrs isa NamedTuple
    @test isnothing( mv.format_headline_numbers( merge( h, (; median_metr1=nothing, median_metr2=nothing ))).median_metrs )
end

@testset "graphs" begin
    graphs = mv.construct_images( settings, results, summary, sys )
    @test collect( keys( graphs )) == collect( keys( mv.AVAILABLE_GRAPHS ))
    for (k,v) in pairs( graphs )
        @test v.data isa Figure
    end
    # build and render in parallel, as a web server might
    svgs = fetch.([Threads.@spawn begin
        gs = mv.construct_images( settings, results, summary, sys )
        [mv.fig_to_svg_string( g.data ) for g in gs]
    end for _ in 1:4])
    @test all( s -> length( s ) == length( graphs ), svgs )
    @test all( s -> all( occursin( "<svg", x ) for x in s ), svgs )
end

@testset "METR change and decile charts" begin
    data = mv.construct_chart_data( settings, results, summary, sys; which=[:metrs_change, :metrs_by_decile] )
    p = mv.paired_metrs( mv.RunOutput( settings, results, summary, sys ))
    ch = data.metrs_change.panels[1,1]
    # every person with a METR is in some bar, and the bars are centred on 0
    @test sum( ch.series[1].counts ) ≈ sum( p.weight )
    edges = ch.series[1].edges
    @test any( i -> edges[i] < 0 < edges[i+1] && edges[i] ≈ -edges[i+1], 1:length(edges)-1 )
    # the average change line is the weighted mean change
    @test only( ch.reflines ).value ≈ sum( (p.post .- p.pre) .* p.weight ) / sum( p.weight )
    dec = data.metrs_by_decile.panels[1,1]
    @test dec.categories == string.( 1:10 )
    @test all( s -> all( v -> -mv.METR_DENSITY_CAP < v < mv.METR_DENSITY_CAP, s ), dec.series )
end

@testset "chart reference lines match the summary" begin
    # the value of the reference line whose label starts with `prefix`
    function line( chart, prefix )
        ls = filter( r -> startswith( r.label, prefix ), chart.reflines )
        @test length( ls ) == 1
        return only( ls ).value
    end
    data = mv.construct_chart_data( settings, results, summary, sys; which=[:metrs, :metrs2, :hbai] )
    for sysno in 1:2
        m = summary.metrs[sysno]
        # METR means are taken from ScotBen, which leaves out the near-infinite
        # METRs at cliff edges; a mean over all of them runs to thousands of %
        @test line( data.metrs.panels[sysno,1], "Mean" ) ≈ m.mean
        @test line( data.metrs.panels[sysno,1], "Median" ) ≈ m.median
        pp = sysno == 1 ? "Pre" : "Post"
        @test line( data.metrs2.panels[1,1], "Mean - $pp" ) ≈ m.mean
        @test line( data.metrs2.panels[1,1], "Median - $pp" ) ≈ m.median
        @test m.mean < 200
        ih = summary.income_hists[sysno]
        @test line( data.hbai.panels[sysno,1], "Mean" ) ≈ ih.mean
        @test line( data.hbai.panels[sysno,1], "Median" ) ≈ ih.median
        @test line( data.hbai.panels[sysno,1], "60% of median" ) ≈ 0.6 * ih.median
    end
end

# a run without marginal rates or SFC results, and graphs without the systems or results
no_metrs = merge( summary, (; metrs=[], metrs_df=DataFrame()))
no_sfc = merge( results, (; behavioural_results=DataFrame[] ))

@testset "missing items are left out" begin
    tabs = mv.construct_tables( settings, no_sfc, no_metrs, mv.MV_HTML())
    @test :metrs_table ∉ keys( tabs )
    @test :metrs_transitions ∉ keys( tabs )
    @test :sfc ∉ keys( tabs )
    @test :poverty_summary ∈ keys( tabs )
    @test mv.available_tables( settings, no_sfc, no_metrs ) == collect( keys( tabs ))
    # without results, only the SFC table is lost
    @test setdiff( collect( keys( mv.AVAILABLE_TABLES )), mv.available_tables( settings, nothing, summary )) == [:sfc]
    # asking for one that can't be made throws, saying why
    err = try
        mv.construct_tables( settings, results, no_metrs, mv.MV_HTML(); which=[:metrs_table] )
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin( "do_marginal_rates", err.msg )

    graphs = mv.construct_images( settings, results, no_metrs )
    @test :taxable_graph ∉ keys( graphs ) # no systems
    @test isempty( intersect( keys( graphs ), [:metrs, :metrs2, :metrs_hist, :metrs_hist_thumb, :metrs_by_decile, :metrs_change] ))
    @test :summary_graphs ∈ keys( graphs ) # with its METR quadrant left empty
    @test mv.available_graphs( settings, nothing, summary ) ==
        [:lorenz_curve, :lorenz_curve_thumb, :deciles, :deciles_thumb]
    @test_throws ArgumentError mv.construct_images( settings, results, summary; which=[:taxable_graph] )
end

@testset "complete output" begin
    html_tabs = mv.construct_tables( settings, results, summary, mv.MV_HTML())
    typst_tabs = mv.construct_tables( settings, results, summary, mv.MV_TYPST())
    graphs = mv.construct_images( settings, results, summary, sys )
    path, zippath = mv.phunpackify( settings, graphs, typst_tabs, html_tabs, summary )
    @test isfile( zippath )
    @test isfile( joinpath( path, "main-output.pdf" ))
    zipped = [f.name for f in mv.Generic.ZipFile.Reader( zippath ).files]
    @test "alloutput.zip" ∉ zipped
    @test "children_gl.typ" ∈ zipped
    @test "main-output.pdf" ∈ zipped
    @test "available.typ" ∈ zipped
    # the report still compiles with items missing
    html_tabs = mv.construct_tables( settings, no_sfc, no_metrs, mv.MV_HTML())
    typst_tabs = mv.construct_tables( settings, no_sfc, no_metrs, mv.MV_TYPST())
    graphs = mv.construct_images( settings, no_sfc, no_metrs )
    s3 = deepcopy( settings )
    s3.do_marginal_rates = false # so the summaries are written without METRs
    path, zippath = mv.phunpackify( s3, graphs, typst_tabs, html_tabs, no_metrs )
    @test isfile( joinpath( path, "main-output.pdf" ))
    @test ! isfile( joinpath( path, "metrs_table.typ" ))
end

@testset "budget constraints" begin
    hh = FRSHouseholdGetter.get_household(100)
    wage = 20.0
    bc1, bc2 = getbc( settings, hh, sys[1], sys[2], wage )
    before_bc = deepcopy( bc1 )
    @test mv.format_bc( "BC", bc1, mv.MV_HTML()) isa String
    @test mv.format_bc( "BC", bc1, mv.MV_TYPST()) isa String
    @test names( bc1 ) == names( before_bc )
    @test mv.draw_bc( settings, "BC", bc1, bc2 ) isa Figure
end
