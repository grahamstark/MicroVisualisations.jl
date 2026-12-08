#
# Needs the ScotBen data in /mnt/data/ScotBen. Runs the model once (base and a
# flat-tax/UBI reform), then builds every table and graph.
#
using CairoMakie
using DataFrames
using Dates
using Observables
using Random
using Test

import MicroVisualisations as mv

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
include( "generation-functions.jl")

summary, results, settings, sys = do_dummy_run()

@testset "small fixes" begin
    # a change from zero has no % change
    f = mv.format_and_class_full( pre=0.0, post=5.0, up_is_good=true )
    @test f.pct_change_str == "n/a"
    @test f.arrow == "positive_strong"
    # budget constraint labels for any number of points
    @test length( mv.label_offsets( 151 )) == 151
    # decile shading when the top income is below the last histogram bin
    deciles = hcat( (1:10) ./ 10, (1:10) ./ 10, collect(100.0:100:1000), zeros(10))
    @test length( mv.make_colourbins( mv.PRE_COLOURS, collect(0:10:2200), deciles )) == 220
    # rgbstr maps ff to 100%
    @test mv.rgbstr( "#ffffff" ) == "rgb( 100%, 100%, 100%)"
end

@testset "tables" begin
    # the formatters must not change the summary or budget constraint data
    before_gl = deepcopy( summary.gain_lose[2] )
    before_sfc = deepcopy( results.behavioural_results[2] )
    html_tabs = mv.construct_tables( settings, results, summary, mv.MV_HTML())
    typst_tabs = mv.construct_tables( settings, results, summary, mv.MV_TYPST())
    @test isequal( summary.gain_lose[2].ten_gl, before_gl.ten_gl )
    @test isequal( summary.gain_lose[2].dec_gl, before_gl.dec_gl )
    @test isequal( results.behavioural_results[2], before_sfc )
    @test Set( keys( html_tabs )) == Set( keys( mv.AVAILABLE_TABLES ))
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
end

@testset "graphs" begin
    graphs = mv.construct_images( settings, results, summary, sys )
    @test Set( keys( graphs )) == Set( keys( mv.AVAILABLE_GRAPHS ))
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

@testset "complete output" begin
    html_tabs = mv.construct_tables( settings, results, summary, mv.MV_HTML())
    typst_tabs = mv.construct_tables( settings, results, summary, mv.MV_TYPST())
    graphs = mv.construct_images( settings, results, summary, sys )
    path, zippath = mv.phunpackify( settings, graphs, typst_tabs, html_tabs, summary )
    @test isfile( zippath )
    @test isfile( joinpath( path, "main-output.pdf" ))
    zipped = [f.name for f in mv.ZipFile.Reader( zippath ).files]
    @test "alloutput.zip" ∉ zipped
    @test "children_gl.typ" ∈ zipped
    @test "main-output.pdf" ∈ zipped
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
