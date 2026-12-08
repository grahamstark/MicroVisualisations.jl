"""
Tables and graphs for ScotBen runs.

The package is in two parts:

* `MicroVisualisations.Generic` (`src/generic/`) knows nothing about ScotBen:
  table and chart data types, and renderers to HTML, Typst and Makie.
* the ScotBen adapter (`src/scotben/`, the rest of this module) turns
  ScotBen's results and summaries into those types, and decides which tables
  and graphs a run can make.

The entry points are `construct_tables`, `construct_images`, `phunpackify`
and `format_headline_numbers`.

Thread safety: always pass the axis to Makie calls, render through
`Generic.RENDER_LOCK`, and never change the results or summary data passed
in. See `src/generic/makie-charts.jl`.
"""
module MicroVisualisations

include( "generic/Generic.jl" )
using .Generic
import .Generic: render, fig_to_svg_string, dump_images, dump_tables,
    fc, fm, fpw, gf0, gf1, gf2,
    PRE_COLOURS, POST_COLOURS, PRE_COLOUR, POST_COLOUR, PRE_COLOUR_BOLD, POST_COLOUR_BOLD

using CairoMakie
using DataFrames
using DataStructures
using Format
using PrettyTables
using Random
using StatsBase

using ScottishTaxBenefitModel
using ScottishTaxBenefitModel.BCCalcs
using ScottishTaxBenefitModel.Definitions
using ScottishTaxBenefitModel.RunSettings
using ScottishTaxBenefitModel.SimplePovertyCounts: GroupPoverty
using ScottishTaxBenefitModel.STBOutput
using ScottishTaxBenefitModel.Utils

export
    AVAILABLE_GRAPHS,
    AVAILABLE_OTHER_ITEMS,
    AVAILABLE_TABLES,
    MV_HTML,
    MV_TYPST,
    available_graphs,
    available_tables,
    construct_chart_data,
    construct_images,
    construct_table_data,
    construct_tables,
    dump_images,
    dump_tables,
    fig_to_svg_string,
    format_headline_numbers,
    phunpackify,
    run_settings_to_df

const MICRO_DIR = joinpath( dirname( pathof( MicroVisualisations )), ".." )

const AVAILABLE_OTHER_ITEMS = OrderedDict([
    :headline_numbers => "A summary of headline numbers."])

include( "scotben/registry.jl" )
include( "scotben/table-data.jl" )
include( "scotben/tables.jl" )
include( "scotben/charts.jl" )
include( "scotben/output.jl" )

function __init__()
    CairoMakie.activate!(type = "svg")
end

end
