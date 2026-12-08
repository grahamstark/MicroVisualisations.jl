# Review of MicroVisualisations.jl

Claude (Opus 5.5), 7 December 2026. This covers the code at `2cd3a60` plus the
uncommitted docstring in `src/standard-formats.jl`. Nothing in the package has been
changed.

I couldn't run the package's own tests, because they need ScotBen data under
`/mnt/data` and a `sample_output` directory that isn't in the repo. The timings
and the thread test below use CairoMakie on synthetic data, from this package's
environment. The scripts are in the session scratchpad and are summarised here.

You asked five questions:

1. [How bad is the code?](#1-how-bad-is-the-code)
2. [Can it be made more efficient?](#2-efficiency)
3. [Can it be made more generic?](#3-making-it-generic)
4. [Could the graphics be drawn client-side?](#4-client-side-graphics)
5. [Can it be made thread-safe?](#5-thread-safety)

## Summary

* **It isn't bad, it's ad hoc.** The structure is sensible: plain functions, one
  per chart or table, with a type for each output format, and the figures look
  thought-out. The problems are the usual ones for code that grew alongside a
  model:
  * a dozen real bugs, listed below. A few produce wrong output without any error;
  * a lot of duplicated and dead code;
  * no tests that check anything;
  * eleven dependencies that the live code doesn't use.
* **It isn't thread-safe today, and I can show why.** Several functions call
  `axislegend()` or `text!` without naming an axis, so Makie uses a global
  "current axis". With 4 threads, the current axis belonged to *another task* in
  390 of 400 trials, and 381 of the tasks threw. Two users requesting output at the
  same moment can get each other's legends, or crash. The fix is easy: always pass
  the axis.
* **Speed after the first call is fine.** A four-panel figure on 50,000 rows takes
  0.08 s to build and 0.05 s to write as SVG; PNG takes 0.4 s. **The first call is
  what's slow:** about 17 s to build and 5 s to render, because Makie compiles
  everything on first use. In a web server, the first user after each restart waits
  over 20 seconds. A precompile workload in the package fixes most of that.
* **Making it generic means splitting it in two.** Separate computing *what to
  draw*, which is pure Julia and can be generic, from *drawing it*. The ScotBen
  dependency then becomes a thin adapter layer.
* **Client-side JavaScript is a good fit for the web pages,** because the charts are
  drawn from small summaries (histogram bins, deciles, 50 Lorenz points), not
  microdata. The PDF report still needs static images, from Makie or from Typst
  itself.

## 1. How bad is the code?

### Bugs

Roughly in order of how much they matter.

**Wrong output, no error:**

1. **The poverty line is never shown in the run-settings table.**
   `run_settings_to_df` (`src/table-generation.jl:226`) compares
   `settings.ineq_income_measure` with `pl_from_settings`, but it should compare
   `settings.poverty_line_source`. The two are different enums, so the test is
   never true.
2. **The "Children" gain–lose figure in the PDF shows the decile table.** In
   `typst/standard-template.typ`, the figure captioned "by Number of Children"
   includes `dec_gl.typ`, not `children_gl.typ`. The region table (`reg_gl`) isn't
   included at all.
3. **The METR explanation in the template is backwards.** It says METRs are "the %
   of the next £1 you earn that you get to keep", then correctly says 100% means
   you keep none of it. It should say "the % … that is taken in tax and withdrawn
   benefits".
4. **A mislabelled column in the detailed costs table.**
   `detailed_cost_dataframe` (`src/summary-dataframe-conversions.jl:139`) labels the
   *before* amounts "Values(After) £m". It also relies on the hard-coded column
   range `33:98`, which the FIXME admits. Any new income item in ScotBen moves the
   columns, and the table goes wrong without any error. Select the columns by name.
5. **`cleanup_mr_crosstab` adds the same cell to itself**
   (`src/tables-common.jl:169`): `df[end-1,end]+df[end-1,end]`. The comment says it
   checks the sums of a row and a column, so one index is presumably wrong. As
   written, the "less than 0" column is only dropped when one cell is zero, not
   when the whole column is. There's also a stray `@show`.
6. **The zip file includes a half-written copy of itself.** In `phunpackify`, the
   zip file is created in `path` and *then* `readdir(path)` is zipped, so
   `alloutput.zip` reads itself while it's being written. Create the zip outside
   the directory, or skip it in the loop. A subdirectory in `path` would also make
   `open` fail.
7. **`zip_dump` writes empty files.** In `src/gen-functions.jl`,
   `ZipFile.addfile(io, f)` adds an entry but nothing is written to it, so the zip
   has the right names and no content. It looks unused; delete it or fix it.
8. **Hard-coded heights assume Scotland's population.**
   * The mean, median and poverty-line markers are lines drawn to `10_000 *
     bandwidth` or `1_300_000` people.
   * The taxable-income chart fixes the y-axis at `ylims!(ax, 0, 100_000)` and
     places its key at data coordinates (2800, mheight − 12,000).
   * For a UK run, a different weighting or a different band width, the lines are
     too short or stretch the axis, bars are clipped, and the key drifts off the
     chart.

   `vlines!` draws a line the full height of the axis whatever the scale. A
   `Legend` with coloured patches would replace the hand-placed key.
9. **`draw_summary_graphs_v2` ignores the income measure setting.** It always plots
   `eq_bhc_net_income`, while the rest of the package uses
   `settings.ineq_income_measure`.
10. **The formats mutate their inputs.**
    * `format_gain_lose` (both versions) and `format_sfc` run
      `gl[!,1] = pretty.(gl[!,1])`, which changes the summary's own DataFrame;
    * `format_bc` adds columns to the budget-constraint frame.

    So building the HTML tables and then the Typst tables applies `pretty` twice
    to the same data. It's also a data race if two threads format the same
    summary (see section 5). Format a copy, or apply `pretty` in a formatter.
11. **Index positions are tied to the defaults of another package.**
    `ineq_dataframe` takes `atkinson[2]`, `[4]` and `[8]` and calls them ε = 0.5, 1
    and 2. `pov_dataframe` takes `foster_greer_thorbecke[5]` as α = 2. These are
    right *for PovertyAndInequalityMeasures' current defaults* and silently wrong
    if those ever change. Look the values up instead:
    `findfirst(==(1.0), ineq.atkinson_es)`.
12. **The positive-subset measures aren't labelled as such.** Watts, Sen and the
    Atkinson indices now come from the households positive in every run, but the
    tables give them the same labels as the full-sample measures. Add "(positive
    incomes)" or a footnote saying what was left out, using the counts ScotBen now
    stores.

**Crashes, mostly in less-used paths:**

13. **`format_and_class` calls `fp2`, which doesn't exist**
    (`src/standard-formats.jl:122`), so any call throws `UndefVarError`.
14. **`MV_MARKDOWN` is exported but has no methods.** `construct_tables(...,
    MV_MARKDOWN())` throws a `MethodError` on the first table. Either implement it
    or remove it.
15. **`make_colourbins` can index past the tenth decile.** It moves to the next
    decile whenever a bin edge passes the current decile's upper bound. If the
    highest income is below the top bin edge (2,190), for example for a small
    subgroup or a low-income measure, `decile` reaches 11 and `deciles[11,3]` throws
    a `BoundsError`.
16. **`OFFSETS` holds 100 entries,** so `draw_bc` throws for a budget constraint with
    more than 100 points.
17. **`html_table_style` is declared `::String` but returns an `HtmlTableStyle`**, so
    calling it throws. It looks unused.
18. **Two `@assert` messages use undefined variables.** The messages in the two
    `f_tablebody` closures use `r` and `c`, which don't exist there, so the
    assertion would throw `UndefVarError` instead of its message.

**Smaller things:**

* `format_and_class_full` works out a percentage change from zero by dividing by
  the *post* value, so any change from 0 shows as ±100%. "n/a" or "new" would be
  more honest.
* In `fz` and `fb`, `v ≈ 0` is the same as `v == 0`, because `isapprox` with zero
  has no tolerance unless you pass `atol`. So floating-point noise prints as "£0",
  not "No Change".
* `format_sfc` (HTML) defines the change-column highlighter `h7` but never passes
  it, so the colour coding the docstring describes never happens. The other
  highlighter uses `"font_weight"`, where CSS needs `"font-weight"`.
* `AVAILABLE_GRAPHS` contains code strings that don't match `construct_images`.
  `lorenz_curve_thumb` says `thumbnail=false`, `metrs` and `metrs2` both say
  `draw_metrs_hist`, and `summary_graphs` is empty. The `OneEntry` descriptions for
  `metrs` and `metrs2` are the wrong way round: `metrs2` is the single chart in 1%
  bands.
* `OneEntry.formats` is never read. `dump_images` always writes SVG, and one
  format is misspelt `"tpst"`.
* The HBAI charts set negative incomes to £0 and incomes above £2,200 to £2,200, so
  both ends show a spike that isn't labelled.
* The "More Detail" buttons in `format_bc` get random ids
  (`rand(100000:100000000)`). With many rows, two can collide; use the row number.
* Six formatter closures end with a stray `s` after the `return`. It's dead code
  and harmless, but it looks like a bug when you read it.

### Structure and housekeeping

* **Dead code:**
  * `src/text_html_libs.jl` (604 lines) and `src/examples.jl` are never
    `include`d. Several of their functions share names with live ones, which is
    confusing when you search;
  * also unused: `reverse_crosstab` (it says so), `fmbc`, `zip_dump`, `DEFAULT_SYS`
    (built at precompile time), and `html_id_crosstab_fm` (it says it doesn't work).
* **Duplication:**
  * `draw_hbai_clone!` and `draw_hbai_thumbnail!` are the same function apart from
    the legend;
  * the "drop missing METRs, convert to Float64, clamp" block appears five times;
  * the HTML and Typst table files are about 80% the same. The parts that really
    differ are the colour and style vocabulary (`"color"` against `"text-fill"`,
    CSS against Typst colours). One table description, rendered by two small
    backends, would halve the code and stop the two versions drifting apart, as
    they already have: the Typst `format_sfc` has lost its colour logic.
* **Dependencies:**
  * declared but unused by the live code: Observables, ZipArchives, Documenter,
    Dates, FreqTables, HypertextLiteral, Preferences, Markdown, UUIDs,
    BudgetConstraints and CSV;
  * both ZipFile and ZipArchives are declared, and only ZipFile is used;
  * `Markdown` and `ScottishTaxBenefitModel.Definitions` are each loaded twice;
  * Documenter belongs in `docs/Project.toml`, not in the package;
  * removing these would noticeably cut load time.
* **Compat:**
  * entries like `"0,1"` accept versions that may never have worked;
  * `julia = "1"` contradicts `Dates = "1.11.0"`;
  * the `[preferences.ScottishTaxBenefitModel]` block in this package's
    `Project.toml` sets ScotBen's run options for anyone using this environment,
    which is surprising for a library.
* **Logging:** `println` and `@show` in `pov_dataframe`, `mr_dataframe`,
  `dump_tables` and `cleanup_mr_crosstab` will interleave in a server log. Use
  `@debug`.
* **Tests:**
  * `test/runtests.jl` runs everything and checks only that nothing throws: it has
    no `@test`;
  * it needs `/mnt/data` and a `sample_output` directory that isn't in the repo,
    so it can't run in CI.

  A small saved summary (a few hundred synthetic households) committed under
  `test/data` would let you test each table and chart in CI. For the tables, the
  check would be "the output contains these numbers"; for the charts, "the figure
  has these axes and plot types".
* **Fonts:** "Gill Sans", "Liberation Sans Narrow" and "Palatino Linotype" must be
  installed on the server. If they aren't, Makie and Typst fall back to other
  fonts, or fail, depending on the version. Bundling free fonts in the repo and
  pointing Makie and Typst at them would make the output the same on every machine.

## 2. Efficiency

Measured with CairoMakie on synthetic data, 50,000 weighted observations, using
a figure like `draw_summary_graphs`: a 220-bin weighted histogram, a weighted
density, a bar chart and a line chart, 2100×1297 px.

| | First call in a fresh session | Afterwards |
|---|---|---|
| Build the `Figure` | 17.0 s | 0.08 s |
| Write SVG (79 KiB) | 4.8 s | 0.05 s |
| Write PNG (196 KiB) | 1.8 s | 0.37–0.50 s |
| 16 SVG figures, one after another | | 2.3 s |
| 16 SVG figures, 4 threads | | 1.2 s |

So:

* **Compilation latency is the cost that matters.** After a server restart, the
  first user waits more than 20 seconds; everyone after that waits a fraction of a
  second. Add a `PrecompileTools.@compile_workload` to the package that builds and
  renders one small figure of each kind (hist, density, barplot, lines, scatter,
  text, legend) and one table of each format. That moves most of the compilation
  into the package's precompile step. A server could also render a dummy output at
  start-up, before accepting requests.
* **`construct_images` draws everything, every time:** 12 figures, including two
  copies of the Lorenz curve and four versions of the METR chart. It even draws
  the METR charts when `do_marginal_rates` is false. With nothing to plot they will
  probably throw on an empty mean, the risk the FIXME in `construct_tables` notes
  for the tables. Make the outputs lazy: a dictionary of functions, so a request
  builds only what it shows. That would also make `AVAILABLE_GRAPHS` the actual
  list instead of documentation of it.
* **Prefer SVG to PNG** on the web. It's 8 times faster to write and scales
  cleanly. Write PNGs only for the zip download, if anyone needs them.
* **Avoid copying whole DataFrames.** `ind[.!ismissing.(ind.metr), :]` copies
  *every column* of the individual-level results just to use `metr` and `weight`,
  five times per call. Use `select` on the two columns first, or work on vectors:
  `m = .!ismissing.(ind.metr); metr = Float64.(ind.metr[m]); w = ind.weight[m]`.
  Also, `deepcopy(col)` followed by `max.(…)` makes a copy that is never needed.
* **Bin once.** The histogram charts re-bin the microdata. ScotBen already computes
  `income_hists` and the deciles in `summary`. If the summary also stored the
  weighted bin counts, the charts would need only the summary, not the results
  frames. That's a large memory saving per request in a web app, and it's the key
  to the next two sections.
* **Typst.** `phunpackify` compiles every table to its own PDF, about 16
  subprocesses, and then the main report. If the per-table PDFs aren't used,
  dropping them saves most of the Typst time. The TODO says they're broken anyway.

## 3. Making it generic

What ties the code to ScotBen at present:

* **types:** `Settings`, `TaxBenefitSystem`, `GroupPoverty`;
* **lookup tables:** `INEQ_INCOME_MEASURE_STRS`, `TARGET_BC_INCOMES_STRS`,
  `MT_ROUTING_STRS`, `POVERTY_LINE_SOURCE_STRS`;
* **helpers:** `Utils.pretty`, `basiccensor`, `BCCalcs.get_char_labels`;
* **column names:** `:weighted_people`, `:metr`, `:it_non_savings_taxable`,
  `:eq_bhc_net_income`, `:net_cost`, `:employers_ni`;
* **the summary's structure:** `summary.gain_lose[2].ten_gl`,
  `summary.quantiles[1][:,1]` and so on;
* **Scottish content:** income tax bands, SFC behavioural corrections, and the
  "Scottish Income Tax" labels;
* **positions:** the `33:98` column range and the `COST_UP_GOOD` vectors, which
  must line up with `COST_ITEMS` row by row.

Almost none of that is needed by the charts themselves. A Lorenz curve needs two
vectors; a decile bar chart needs ten numbers; an income histogram needs bin
edges, counts, colours and some reference lines. I'd split the package into
three layers:

1. **Chart data:** plain structs or NamedTuples with no ScotBen and no Makie, such
   as:
   ```julia
   struct HistogramData
       edges::Vector{Float64}
       counts::Vector{Float64}          # weighted
       band_colours::Vector{Int}        # which shading each bin gets, e.g. by decile
       markers::Vector{Pair{String,Float64}}   # "Mean" => 512.3, "Median" => 455.0, ...
       xlabel::String
       ylabel::String
   end
   struct LorenzData; popshare; pre; post; end
   struct ComparisonTable; rows; before; after; change; up_is_good; caption; end
   ```
   These would be cheap to build, easy to test, and safe to share between threads,
   because nothing ever changes them once built. ScotBen, or any other model, would
   produce them.
2. **Renderers**, one per output: Makie (SVG/PNG), HTML, Typst, and possibly
   Vega-Lite JSON (section 4). Each takes chart data and returns a figure, a string
   or JSON. None of them knows about ScotBen.
3. **A ScotBen adapter:** `summary → Vector{ChartData}`. This is the only place
   that knows column names, enum labels and Scottish tax bands. It could live in
   ScotBen's `STBOutput`, since it only builds plain structs and needs no graphics,
   or in a package extension here, loaded only when ScotBen is.

The colour logic (`up_is_good`, red and green by good and bad, decile shading)
belongs in layer 1, as *meaning*: "this cell is an improvement". Layer 2 then
decides that an improvement is `#d1e7dd` in HTML and `rgb(82%, 91%, 87%)` in Typst.
That also removes the HTML and Typst duplication described in section 1.

This can be done gradually, one chart or table at a time, keeping the current
functions as wrappers.

## 4. Client-side graphics

Yes, and it suits this package well. Every chart here can be drawn from a few
kilobytes of summary data. The options:

| | What the server sends | Pros | Cons |
|---|---|---|---|
| **Vega-Lite** (vega-embed) | a JSON spec with the data inline | declarative; the spec is just data, easy to build from Julia with no library; tooltips and zoom; can also produce SVG or PNG on a server with `vl-convert` | a new grammar to learn; complicated layouts take some fiddling |
| **Observable Plot** | data as JSON, plus a short script | concise; good defaults; small | each chart is code, not a spec |
| **Plotly.js** (PlotlyBase.jl to build specs) | JSON spec | Julia support exists; very interactive | large library (~3 MB); heavier look |
| **ECharts / Chart.js** | data + options | fast, small | weaker for statistical charts such as weighted density |

Benefits for ScotBen:

* **No Makie on the web server:** no 20-second warm-up, no CairoMakie dependency,
  and no thread-safety question for graphics, because the browser draws them.
* **Interactivity:** hover over a decile to see the exact change; click to show the
  example households a cell already marks with `data-row` and `data-col` (the
  feature `html_id_crosstab_fm` was trying to provide).
* **Disclosure control:** only aggregates leave the server. That's worth having
  when the data are FRS or HBAI.
* **Payload:** a 220-bin histogram is about 220 numbers, against 79 KiB of SVG.

What it doesn't solve is the **PDF report**, which needs static images. There are
two options:

* **Keep Makie for the PDF only.** It renders the same chart data (layer 1) and runs
  as a batch job, where latency and thread-safety matter less.
* **Draw the charts in Typst.** Typst has plotting packages (Lilaq, and CeTZ-plot)
  that draw charts from data inside the document. The PDF would then need no
  images at all. You would write `HistogramData` out as a small CSV or JSON file
  and the template would draw it. This would remove Makie entirely. I haven't
  tried them at this scale, so treat it as something to try on one chart first.

Either way, the chart-data layer from section 3 is the prerequisite. Once charts
are data, adding a Vega-Lite renderer is a small JSON-writing function per chart
type, and the Makie and HTML/Typst renderers carry on alongside it.

## 5. Thread safety

### What goes wrong

**1. Makie's "current axis" is global.** `axislegend()` without an axis, and
`text!(x, y; ...)` without an axis, use `current_axis()`, which is shared by the
whole process. This package does that in `draw_metrs_hist!`, `draw_bc`,
`draw_mr_hists`, `draw_lorenz_curve!` and the tax-band key in
`draw_incomes_vs_bands!`.

I tested this with 400 tasks on 4 threads. Each task made its own figure, plotted,
and then called `axislegend()`, as those functions do. The current axis was
another task's in **390 of 400**, and **381 tasks threw**. The script is
`/tmp/claude-1000/s/964607210390/scratchpad/mv/race.jl`. In a web server this
shows up as a missing legend, a legend on someone else's chart, or a 500 error,
and only under load. The fix: pass the axis every time, `axislegend(ax; ...)` and
`text!(ax, x, y; ...)`, and never call `current_figure()` or `current_axis()`.

With explicit axes, 16 figures rendered in parallel on 4 threads without errors,
in half the time of rendering them one after another. That's encouraging but not
proof. Makie doesn't promise thread safety, and its font and glyph caches have
had threading bugs in the past.

**2. Shared data is modified.** `format_gain_lose`, `format_sfc` and `format_bc`
change the DataFrames they're given (section 1, item 10). Two threads formatting
the same summary, for example the HTML and Typst versions built in parallel,
write to the same column at once.

**3. Global settings.** `CairoMakie.activate!(type = "svg")` in `__init__` is a
process-wide setting. It's harmless if nothing else changes it. But any code that
calls `activate!`, `set_theme!` or `update_theme!` per request affects every
other request in progress. The `BG_*` colours are non-`const` globals; nothing
writes to them, but make them `const` so nothing can.

**4. Files.** `phunpackify` uses a random directory per call, which is safe.
`zip_dump` writes `$(run_name).zip` in `output_dir`, so two users with the
default run name overwrite each other. Use the same random directory for
everything.

**5. Logging.** `println` from several threads interleaves lines in the log. It's
not dangerous, just unreadable. Use `@debug` or `@info`, which take a lock.

### Recommendations, cheapest first

1. **Pass the axis everywhere.** Six call sites: `src/graphics-generation.jl`
   lines 327, 478, 483, 626, 648 and 672. This fixes the bug I
   demonstrated.
2. **Stop changing inputs.** Format copies, or move `pretty` into the formatter.
3. **Put one lock around rendering** as a safety net while Makie doesn't guarantee
   thread safety:
   ```julia
   const RENDER_LOCK = ReentrantLock()
   function fig_to_svg_string(f::Figure)
       buf = IOBuffer()
       lock(RENDER_LOCK) do
           show(buf, MIME"image/svg+xml"(), f)
       end
       return String(take!(buf))
   end
   ```
   Building figures can stay parallel and only the Cairo drawing is serialised.
   At 0.05 s per SVG that is about 20 charts a second, plenty for this use.
4. **For full isolation, render in a separate worker process,** either with
   `Distributed` or as a small rendering service. The web process sends chart data
   (section 3) and receives SVG. A crash or a slow render can't affect the model
   process, and the model's own server needs no Makie at all.
5. **Or, as in section 4,** let the browser draw the web charts and keep server
   rendering for the PDF batch job. Then graphics thread safety stops mattering in
   the web path.

The Typst step already runs as a separate process per call, so it's safe as long
as each call has its own directory, which it does.

## Suggested order

1. Fix the axis calls (thread safety) and the input mutation.
2. Fix the wrong-output bugs: items 1–12, which are each small.
3. Remove dead code and unused dependencies, and add a precompile workload.
4. Add a small committed test summary and real `@test`s, so CI can run.
5. Introduce the chart-data layer one chart at a time, starting with the Lorenz
   curve and the deciles bar chart, which are the simplest.
6. Then decide between Vega-Lite in the browser and Typst-drawn charts for the
   PDF, trying each on one chart.
