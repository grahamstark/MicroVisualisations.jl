# How MicroVisualisations is organised

The package has two parts. Only the second knows about ScotBen.

```
src/
  MicroVisualisations.jl   the package: loads Generic, then the ScotBen adapter
  generic/                 module MicroVisualisations.Generic: no ScotBen
    Generic.jl
    formats.jl             MV_HTML/MV_TYPST, colours, number formatting
    table-types.jl         what a table says
    html-tables.jl         render(table, MV_HTML()) -> String
    typst-tables.jl        render(table, MV_TYPST()) -> String
    chart-types.jl         what a chart shows; binning and shading helpers
    makie-charts.jl        render(ChartGrid) -> Makie Figure; RENDER_LOCK
    report.jl              write files, compile the Typst report, zip
  scotben/                 the ScotBen adapter
    registry.jl            what each table/graph needs from a run
    table-data.jl          ScotBen summary -> table types
    tables.jl              the TABLES registry; construct_tables
    charts.jl              ScotBen results/summary -> chart types; the GRAPHS registry; construct_images
    output.jl              phunpackify
typst/standard-template.typ  the PDF report
```

## The flow

```
ScotBen results/summary ──(adapter)──> table/chart data ──(render)──> HTML / Typst / Figure
```

For example, the poverty table:

```julia
data = poverty_table( summary.poverty[1], summary.poverty[2], ... )  # a ComparisonTable
render( data, MV_HTML() )   # an HTML string
render( data, MV_TYPST() )  # a Typst string
```

`construct_table_data` and `construct_chart_data` return the data without
rendering it. That's the layer a JavaScript front end, or another model,
would use.

## The data types

Tables:

| Type | What it is | Used for |
|---|---|---|
| `ComparisonTable` | items, before, after, and whether up is good for each | costs, poverty, inequality |
| `GainLoseTable` | counts of gainers and losers by a characteristic | the `*_gl` tables |
| `TransitionTable` | a square before/after matrix with totals | poverty and METR transitions |
| `LabelledTable` | labels then numbers or strings: the catch-all | run settings, detailed costs, METRs |
| `OverallCost` | one number: net revenue, £m | the one-line cost message |
| `BudgetConstraintTable` | the points of a budget constraint | `format_bc` |

The SFC table is laid out by ScotBen's `SFCBehavioural`, so its type
(`SFCTable`) and its renderers live in the adapter.

Charts: `HistogramChart` (made of `HistSeries`, with `RefLine`s, a colour key
and an optional `StepLine` on a second axis), `DensityChart`, `BarChart`,
`LorenzChart` and `BudgetConstraintChart`. A `ChartGrid` arranges them and
says which axes are linked. Histograms are binned when the data is built
(`weighted_bins`), so a histogram holds a few hundred numbers, not the
microdata. The density plots still hold the microdata.

## Tables and graphs a run can't make

Each table and graph in `TABLES` and `GRAPHS` lists what it needs beyond the
summary (`REQUIREMENTS` in `registry.jl`):

| Requirement | Met when | Needed by |
|---|---|---|
| `:results` | `results` isn't `nothing` | every graph except the Lorenz curves and deciles |
| `:metrs` | `summary.metrs` isn't empty | the METR tables and graphs |
| `:sfc` | `results.behavioural_results` has both systems | the SFC table |
| `:systems` | `sys` has both systems | the taxable income graph |

The checks look at the data, not at the settings.

* `construct_tables(...)` and `construct_images(...)` make every item the run
  can make and leave out the rest. `available_tables` and `available_graphs`
  list which those are.
* With `which=[...]`, they make exactly those items, and throw if one can't be
  made, saying what's missing.
* Nothing is skipped because building it failed. An error while building an
  item that the run *can* make is thrown as usual.

`write_report` writes `available.typ`, listing the items that were made, and
the report template includes each table and figure only if it's listed.

## Adding a table

1. If no existing type fits, add one to `generic/table-types.jl`, with
   `render` methods in `html-tables.jl` and `typst-tables.jl`.
2. Write a function in `scotben/table-data.jl` from the summary to that type.
3. Add an entry to `TABLES` in `scotben/tables.jl`: a description, its
   requirements, and `o -> your_function( o.summary... )`.
4. If it belongs in the PDF, add `#if has("name") [...]` to the template.

Graphs work the same way, with `GRAPHS` in `scotben/charts.jl`.
