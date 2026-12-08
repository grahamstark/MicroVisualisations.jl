# Claude Code session: reviewing and fixing MicroVisualisations.jl, 7–8 December 2026

This is a record of the MicroVisualisations part of a Claude Code session between Graham Stark and Claude (Opus 5.5). Earlier parts of the same session, about PovertyAndInequalityMeasures.jl and its use in ScotBen, are in `~/julia/claude/docs/claude_session_2026-12-07_pim-release-and-microvisualisations.md`.

The user's messages are quoted exactly. Claude's replies are condensed, and tool output is left out except where the numbers or error messages matter.

---

## 1. The review

> **User:** The next package to look at (sorry about all this) is ~/julia/vw/MicroVisualisations.jl . This bundles together Makie graphics and table generation routines for the model. It's kept separate to aviod dependences on Makie and the like in the model itself. Questions might be: 1) how shit is the code generally 2) can it be made more efficient 3) can it be made more generic, with less or no dependence on the Scottish model; 4) could we generate the graphics in other ways such as client-side javascript 5) could we make it more-or-less thread-safe (the code is used in web applications).

**Claude** read all the live source, the tests and the Typst report template.

> **User:** thanks. I'll be back in the morning GMT

**Claude** finished the review while Graham was away. It couldn't run the package's tests, which need ScotBen data and a `sample_output` directory that isn't in the repo. So it measured CairoMakie on synthetic data in the package's environment.

**Timings,** for a four-panel figure on 50,000 weighted rows:

| | First call | Afterwards |
|---|---|---|
| Build the figure | 17.0 s | 0.08 s |
| Write SVG | 4.8 s | 0.05 s |
| Write PNG | 1.8 s | about 0.4 s |
| 16 figures, serial / 4 threads | | 2.3 s / 1.2 s |

**Thread test:** 400 tasks on 4 threads each built a figure and called `axislegend()` without naming an axis, as six places in the package did. Makie's global "current axis" belonged to another task in **390 of 400** cases, and **381 tasks threw**.

The review, `docs/claude_review_2026-12-07.md`, answered the five questions:

1. **Code quality.** It isn't bad, just ad hoc. Claude listed about 18 bugs. Several gave wrong output with no error:
   * the poverty line never appeared in the run-settings table;
   * the PDF's "children" table was really the decile table;
   * the METR explanation was backwards;
   * a detailed-costs column was mislabelled, and the columns were picked by position;
   * the output zip contained a copy of itself;
   * formatters changed the summary data they were given;
   * chart heights were hard-coded for Scotland's population;
   * some values were looked up by their position in PIM's default parameters.

   There were also about 600 lines of unused code, 11 unused dependencies, and tests with no `@test`.
2. **Efficiency.** The cost is first-call compilation, about 22 s after each restart. A precompile workload would fix most of that. Also: build only the charts a request needs, avoid copying whole DataFrames, prefer SVG, and bin the data once.
3. **Making it generic.** Split the package into three layers:
   * plain chart-data structs;
   * renderers for Makie, HTML and Typst;
   * a thin ScotBen adapter.
4. **Client-side graphics.** A good fit, for example with Vega-Lite, because the charts are drawn from small aggregates. The PDF would still need static images.
5. **Thread safety.** Pass the axis explicitly, stop changing inputs, add a render lock, or render in a separate process or in the browser.

> **User:** commit the review please

Committed as `4845b6b`, leaving out Graham's uncommitted docstring in `src/standard-formats.jl`.

## 2. Fixing it

> **User:** start on the MicroVisualisations axis fixes. I'd like you to fix the bugs you identified, remove the redundant code, and make the thread changes to axes and the like.

> **User:** Hold off making any Javascript and making this generic for now please, until I've understood what's going on better.

> **User:** Would it help if I added a simple model runner function somewhere in tests/ ?

**Claude:** most of a runner already existed: `do_dummy_run()` in `test/runner-functions.jl`. The data was on this machine in `/mnt/data/ScotBen`, so Claude first tried the existing test as a baseline. It failed before reaching any MicroVisualisations code: `UndefVarError: DataStore not defined`. The Manifest pinned ScotBen to `master`, but `Project.toml`'s `[sources]` asked for `claude-dev`.

### What was changed

**Thread safety:**
* Every Makie call now names its axis: `axislegend(ax; ...)`, and the tax-band key became a real `axislegend(ax, ...)` legend rather than `text!` at hand-placed coordinates.
* Rendering goes through `RENDER_LOCK`, in `fig_to_svg_string` and `dump_images`.
* `format_gain_lose`, `format_sfc` and `format_bc`, in both their HTML and Typst versions, now format a copy instead of changing their input.
* The background colours are `const`, and `println` and `@show` became `@debug`.

**A finding along the way:** Makie drops values on or beyond the last bin edge. A test with `[5, 2200, 2200, 3000]` and bins `0:10:2200` counted only one of the four values. So `min.(incs, 2200)` had never piled high incomes into the last bar, as the review had assumed; it had dropped them. The histograms now leave them out on purpose, and the axis labels say so.

**Bugs fixed:**
* **Run settings:** the poverty line shows when it is set by hand. The code compared the wrong setting, and formatted the line as £ millions; it's now £ per week.
* **Detailed costs:** the `33:98` column range had gone wrong since ScotBen's switch to the single `Income` enum. It ran from `student_grants` to `child_winter_heating_payment`, missing `other_scottish_benefits`, `basic_income` and `other_benefits`. Columns are now picked by name: every `Income`, leaving out items that are zero in both runs. The mislabelled "before" column was fixed too.
* **`cleanup_mr_crosstab`:** now checks the row and column totals, rather than adding one cell to itself.
* **`phunpackify`:** no longer zips its own zip file, and skips directories.
* **Reference lines:** the mean, median and poverty-line markers use `vlines!`, so they span the axis whatever the population. The fixed `ylims!(ax, 0, 100_000)` was removed.
* **`draw_summary_graphs_v2`:** uses the income measure from the settings.
* **Atkinson and FGT values:** looked up by parameter value (`measure_at`), so they throw if a value wasn't computed, rather than silently taking the wrong entry.
* **Positive-subset measures:** Watts, Sen and Atkinson are marked † with a footnote saying what the subset leaves out, using ScotBen's new `household_count_excluded_from_positives` and `people_excluded_from_positives`. `†` was used rather than `*`, which is bold markup in Typst. In the Typst tables the note became a source note under the table, because as a caption it turned into a separately numbered "Table 12".
* **Bounds errors:** `make_colourbins` and `make_rate_bins` can no longer index past their last row, and budget constraints can have any number of points (`label_offsets(n)`).
* **Template:** includes `children_gl.typ` (it had included the decile table), adds the region table, and says METRs are the share of the next £1 "that is taken away".
* **Smaller fixes:**
  * a change from 0 shows "n/a" rather than ±100%;
  * "no change" tests use `ZERO_TOL`, because `isapprox(v, 0)` only matches an exact 0;
  * `rgbstr` divides by 255;
  * the SFC table's change-column colours are applied, and `font-weight` is spelt correctly;
  * `AVAILABLE_GRAPHS` and the graph descriptions are corrected, `"tpst"` became `"typst"`, and the `@assert`s became exceptions;
  * `AVAILABLE_TABLES`, exported but never defined, now exists.

**Removed:**
* the files `src/text_html_libs.jl`, `src/examples.jl` and `src/gen-functions.jl`, none of which were loaded;
* `MV_MARKDOWN`, `reverse_crosstab`, `html_id_crosstab_fm`, `html_table_style`, `draw_mr_hists`, `zip_dump`, `fmbc`, `fmz`, `fz` and `DEFAULT_SYS`;
* `format_and_class`, which called the nonexistent `fp2`;
* the duplicated HBAI and METR code, now the shared helpers `hbai_hist!` and `nonmissing_metrs`;
* 12 unused dependencies: ArgCheck, BudgetConstraints, CSV, Dates, Documenter, FreqTables, HypertextLiteral, Markdown, Observables, Preferences, UUIDs and ZipArchives. Dates and Observables moved to the test target.

**Environment:** `Pkg.rm` failed with `AssertionError: entry.repo.rev == repo.rev`, because of the stale Manifest. Claude moved the old Manifest to the session scratchpad, edited `Project.toml` directly, and let Pkg build a fresh Manifest, which now uses `claude-dev`. Typstry's precompile step writes an `input.typ` into the directory Julia starts in, so Claude deleted the copies it left in the repo and ran later tests from the scratchpad.

**Tests:** `test/runtests.jl` was rewritten with real checks:
* the formatting fixes;
* that tables don't change their inputs, and that the footnote, the poverty line and the detailed costs appear;
* every graph, plus 4 tasks building and rendering all graphs at once;
* the full `phunpackify` output, checking that the zip doesn't contain itself and does contain the PDF and the children table;
* budget constraints, in their own testset at the end.

The `sample_output` loading was removed from `runner-functions.jl`: nothing used it, and it failed at include time.

### Results

With 4 threads, every MicroVisualisations testset passed: small fixes 5, tables 73, graphs 15, complete output 5. The charts were converted to PNG and checked by eye, and the PDF text was checked for the footnotes, the new tables and the corrected METR text.

The budget-constraint testset fails because of a **ScotBen bug on `claude-dev`**: `ArgumentError: invalid index: ScottishTaxBenefitModel.Incomes.wages of type ScottishTaxBenefitModel.Incomes.Income`. At `BCCalcs.jl:306`, `hres2.income - hres.income` gives a plain `Vector`, and `non_zeros` then indexes it with `Income` values. It probably came from the switch to the single enum (`8f1224c1`). ScotBen was not changed.

`test/output-tests-2.jl`, an old trial script that `runtests.jl` doesn't include, still calls the removed `reverse_crosstab`.

## 3. A saved run for the tests

> **User:** /mnt/data/ScotBen/sample_output/run1/ is a complete output collection from a run yesterday, if that helps.

**Claude** checked that `STBOutput.restore_frames` loads it. It takes 7 s to load, 50 s for `FRSHouseholdGetter.initialise` and 20 s for `summarise_frames!`. Categories come back as strings rather than enums, but the summaries build.

The catch is that some charts, such as the taxable-income chart, also need the two tax systems, and `run1` doesn't record them. It isn't the test runner's flat-tax/UBI reform: even the base-system deciles differ.

Claude suggested:
1. keeping `run1` as a fixed test fixture, so the tests don't depend on the current state of ScotBen;
2. saving the systems and settings next to it, for example as JLD2, or saying how it was produced;
3. using the saved run by default, with a switch to run the model fresh.

> **User:** could you please write this transcript into MicroVisualisations/docs as markdown. Thanks.

That is this file.

## Still to do

* **Decide how `run1` was produced,** or save its systems, then wire it into `test/runner-functions.jl`.
* **Commit the fixes.** None of the changes above are committed. They include Graham's own docstring in `src/standard-formats.jl`.
* **Fix ScotBen's `BCCalcs` bug** on `claude-dev`.
* **Delete or update** `test/output-tests-2.jl` and `test/typst-tests.jl`.
* **Later, from the review:**
  * a precompile workload;
  * building only the charts a request needs;
  * tighter compat entries;
  * the generic split and client-side graphics, both on hold.
