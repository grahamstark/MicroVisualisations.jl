# Restructuring MicroVisualisations: missing tables and less ScotBen, 8 December 2026

Notes from a Claude Code session (Claude Opus 5.5), following the review in
`claude_review_2026-12-07.md` and the fixes in `claude_session_2026-12-08.md`.
`structure.md` describes the resulting layout in more detail.

Graham's request:

> I see what you mean now about the table output routine failing if some of the tables in the function's inputs don't exist. Maybe we should have another iteration at this, adding in this and also your suggestions for minimising the dependencies on ScotBen?

## Summary

The package has been rebuilt in two parts. A run that's missing some data now
just leaves out the tables and graphs that need it. All 138 tests pass,
budget constraints included, so the ScotBen BCCalcs fix works. Nothing is
committed yet.

## Missing tables and graphs

* Each table and graph says what it needs from the run:
  * **METRs:** `summary.metrs` must not be empty.
  * **SFC results:** `results.behavioural_results` must hold both systems.
  * **The two tax systems:** `sys` must hold both.
  * **The results frames:** `results` must not be `nothing`.
* The checks look at the data itself, not at `settings`, because a run
  restored from disk may not match the settings passed in.
* `construct_tables` and `construct_images` make everything the run can make
  and leave the rest out. `available_tables` and `available_graphs` say in
  advance what that will be.
* With `which=[...]` you get exactly those items, and it throws if one can't
  be made, saying what's missing (for example "run with
  `settings.do_marginal_rates = true`").
* Nothing is skipped because building it failed. An item the run can make
  that then errors still kills the program.
* The PDF template includes a table or figure only if it was made.
  `write_report` writes an `available.typ` listing them, and each part of the
  template is wrapped in `#if has("metrs_table") [...]`.
* `format_headline_numbers` returns `nothing` for the METR figures when it's
  given `nothing`. But ScotBen's `make_headline_figures` uses **`-1` to mean
  "no METRs"**, which is a return code by another name. It should be changed
  to `nothing`. ScotBen hasn't been changed.

## Less dependence on ScotBen

* **`src/generic/`** is a submodule, `MicroVisualisations.Generic`, with no
  ScotBen in it (a test checks this). It holds:
  * plain table types: `ComparisonTable`, `GainLoseTable`, `TransitionTable`,
    `LabelledTable`, `OverallCost`, `BudgetConstraintTable`;
  * plain chart types: histogram, density, bar, Lorenz and budget-constraint
    charts, laid out in a `ChartGrid`;
  * `render` methods for HTML, Typst and Makie, plus the Typst compile and
    zip step.
* **`src/scotben/`** is the only code that knows ScotBen's column names,
  summary layout and labels. The SFC table stays here because its layout is
  ScotBen's.
* `construct_table_data` and `construct_chart_data` return the data before
  it's rendered. That's the layer a JavaScript front end, or another model,
  would use; no JavaScript has been written.
* **Existing calls don't change.** `construct_tables`, `construct_images`,
  `phunpackify` and `format_headline_numbers` work as before for the web API
  (MicrosimAPIv1) and FES. The old `draw_*` functions are gone apart from
  `draw_bc`.

## Changes you might notice

* Histograms are now binned when the data is built, so a chart holds a few
  hundred numbers rather than the microdata. The HBAI, taxable-income and
  summary charts were checked by eye and look as before. The density plots
  still hold the microdata.
* **Bug fixed in passing:** the costs table dropped rows that were zero but
  not their good/bad colours (the old "HACK" comment). So after any dropped
  row, every later row's red/green was taken from the row above it. The
  colours now stay with their rows.
* The source is 2,417 lines across the two directories, against 2,516 in the
  files removed.

## Tests

`test/runtests.jl`, run with 4 threads:

| Testset | Checks |
|---|---|
| generic: no model | 21 |
| tables | 77 |
| graphs | 15 |
| missing items are left out | 13 |
| complete output (including a report with items missing) | 8 |
| budget constraints | 4 |

## Loose ends

* `src/Project.toml`, an empty, untracked stray containing only `[deps]`, was
  deleted.
* `test/generation-functions.jl`, `test/output-tests-2.jl` and
  `test/typst-tests.jl` call functions that no longer exist; `runtests.jl`
  doesn't include them. Delete them?
* Change ScotBen's `-1` METR sentinel in `make_headline_figures` to `nothing`.
