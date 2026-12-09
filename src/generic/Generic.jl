"""
The part of MicroVisualisations that knows nothing about ScotBen, or about any
other model.

It has two halves:

* **data types** for tables (`ComparisonTable`, `GainLoseTable`, ...) and charts
  (`HistogramChart`, `LorenzChart`, ... arranged in a `ChartGrid`). These are
  plain values: cheap to build, easy to test, and safe to share between threads,
  since nothing changes them once built.
* **renderers**: `render( table, MV_HTML() )` and `render( table, MV_TYPST() )`
  give a `String`; `render( grid )` gives a Makie `Figure`.

A model adapter (for ScotBen, the rest of MicroVisualisations) turns the model's
output into these types. Nothing in this module may `using` a model.

Thread safety: see the note at the top of `makie-charts.jl`.
"""
module Generic

using CairoMakie
using Colors
using DataFrames
using Format
using PrettyTables
using Random
using StatsBase
using Typstry
using ZipFile

export
    AllFormats,
    MV_HTML,
    MV_TYPST,
    OneEntry,
    # tables
    BudgetConstraintTable,
    ComparisonTable,
    GainLoseTable,
    LabelledTable,
    OverallCost,
    TransitionTable,
    # charts
    BarChart,
    BudgetConstraintChart,
    ChartGrid,
    DensityChart,
    DensitySeries,
    GroupedBarChart,
    HistSeries,
    HistogramChart,
    LorenzChart,
    RefLine,
    StepLine,
    XYSeries,
    # rendering and output
    fig_to_svg_string,
    render,
    write_report

"""
One output item: `data` is a rendered table (a `String`) or a Makie `Figure`.
"""
struct OneEntry
    data
    description :: String
    formats :: Vector{String}
end

include( "formats.jl" )
include( "table-types.jl" )
include( "html-tables.jl" )
include( "typst-tables.jl" )
include( "chart-types.jl" )
include( "makie-charts.jl" )
include( "report.jl" )

end
