// Only the tables and figures listed in available.typ were made for this run
// (no METRs unless they were computed, and so on), so each is included only
// if it's there.
#import "available.typ": available
#let has(..names) = names.pos().all(n => n in available)

#set text(font:"Palatino Linotype")
#set heading(numbering:"1.")
#set page(numbering: "1 of 1")
#let fixed(term, color: rgb(20,90,90)) = {
  set text(color, font: "JuliaMono", size:9pt)
  [#term]
}
#show heading: set text(rgb("#448899"), font:"Gill Sans" )
#show link: underline
#show link: set text(blue)

#let table_fonts = ("Liberation Sans Narrow","BellCentennial LT Address","Arial")
#show figure.caption: set text( size:6pt, fill:rgb("#444466"))
#show table. cell: set text( size:6pt, font:table_fonts )

= Main Results<sec:main-results>

#if has("overall_cost_table") [#include("overall_cost_table.typ")]

#if has("summary_graphs") [#figure(
  image( "summary_graphs.svg" ))]

== Costs

#if has("costs_table") [#figure( caption: "estimated costs in £m p.a 2026/7")[ #include("costs_table.typ")]]

== Gainers and Losers<sec:gainlose>

#if has("deciles") [#figure( image("deciles.svg"), caption:"Deciles")]

#if has("gain_lose_summary") [#figure( caption: "Gainers & Losers: Summary (counts of people)")[#include("gain_lose_summary.typ")]]

#if has("ten_gl") [#figure( caption: "Gainers & Losers by Household Tenure (counts of people)")[#include("ten_gl.typ")]]

#if has("hhtype_gl") [#figure( caption: "Gainers & Losers by Number of People in the Household (counts of people)")[#include("hhtype_gl.typ")]]

#if has("dec_gl") [#figure( caption: "Gainers & Losers by Income Decile (counts of people)")[#include("dec_gl.typ")]]

#if has("children_gl") [#figure( caption: "Gainers & Losers by Number of Children in the Household (counts of all people in the household)")[#include("children_gl.typ")]]

#if has("reg_gl") [#figure( caption: "Gainers & Losers by Region (counts of people)")[#include("reg_gl.typ")]]

#if has("metrs_table") [
== Work Incentives - Marginal Effective Tax Rates(METRs) <sec:work-incentives>

METRs are the % of the next £1 you earn that is taken away, through taxes paid and means-tested benefits withdrawn. A METR of 100% means you keep none of the next £1; 0% means
you keep all of it. Figures are for the working-age population only, though they include sick and disabled people, homemakers, students, and the unemployed.

#if has("metrs_change") [#figure(image( "metrs_change.svg"), caption:"Change in each person's METR.")]

#if has("metrs_by_decile") [#figure(image( "metrs_by_decile.svg"), caption:"Mean METRs by income decile.")]

#if has("metrs2") [#figure(image( "metrs2.svg"),caption:"Marginal Effective Tax Rates (METRs).")]

#if has("metrs_hist") [#figure( image("metrs_hist.svg"), caption:"Marginal Effective Tax Rates (METRs).")]

#figure( caption: "METRS")[
   #include("metrs_table.typ")
]

#if has("metrs_transitions") [#figure( caption: "METRS Transitions")[
   #include("metrs_transitions.typ")
]]
]

== Poverty<sec:poverty>

#if has("hbai") [#figure(
    image("hbai.svg"),
    caption: "Disposable Incomes")]

#if has("poverty_summary") [#figure( caption: "Poverty summary")[
   #include("poverty_summary.typ")
]]

#if has("poverty_transitions") [#figure( caption: "Poverty Transitions, using Equivalised BHC Incomes")[
   #include("poverty_transitions.typ")
]]

== Inequality<sec:inequality>

#if has("lorenz_curve") [#figure(image( "lorenz_curve.svg"), caption:"Lorenz Curves")]

#if has("inequality_summary") [#figure( caption: "Inequality Summary")[#include( "inequality_summary.typ")]]


#if has("taxable_graph") or has("sfc") [
== Income Tax<sec:income-tax>

#if has("taxable_graph") [#figure(
    image("taxable_graph.svg"),
    caption: "Taxable Incomes")]


#if has("sfc") [#figure( caption: "SFC Behavioural Correction")[
   #include("sfc.typ")
]]
]

// == Budget Constraints<sec:budget-constraints>
//
//
// #figure(
//    image("bcp.svg"),
//    caption: [This is a Budget Constraint.])
//
== Run Settings<sec:run-settings>

#if has("run_settings_summary") [#figure( caption: "Key Run Assumptions")[#include( "run_settings_summary.typ")]]

