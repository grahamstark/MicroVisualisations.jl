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

#include("overall_cost_table.typ")

#figure(
  image( "summary_graphs.svg" ))

== Costs

#figure( caption: "estimated costs in £m p.a 2026/7")[ #include("costs_table.typ")]

== Gainers and Losers<sec:gainlose>

#figure( image("deciles.svg"), caption:"Deciles")

#figure( caption: "Gainers & Losers: Summary (counts of people)")[#include("gain_lose_summary.typ")]

#figure( caption: "Gainers & Losers by Household Tenure (counts of people)")[#include("ten_gl.typ")]

#figure( caption: "Gainers & Losers by Number of People in the Household (counts of people)")[#include("hhtype_gl.typ")]

#figure( caption: "Gainers & Losers by Income Decile (counts of people)")[#include("dec_gl.typ")]

#figure( caption: "Gainers & Losers by Number of Children in the Household (counts of all people in the household)")[#include("children_gl.typ")]

#figure( caption: "Gainers & Losers by Region (counts of people)")[#include("reg_gl.typ")]

== Work Incentives - Marginal Effective Tax Rates(METRs) <sec:work-incentives>

METRs are the % of the next £1 you earn that is taken away, through taxes paid and means-tested benefits withdrawn. A METR of 100% means you keep none of the next £1; 0% means
you keep all of it. Figures are for the working-age population only, though they include sick and disabled people, homemakers, students, and the unemployed.

#figure(image( "metrs2.svg"),caption:"Marginal Effective Tax Rates (METRs).")

#figure( image("metrs_hist.svg"), caption:"Marginal Effective Tax Rates (METRs).")

#figure( caption: "METRS")[
   #include("metrs_table.typ")
]

#figure( caption: "METRS Transitions")[
   #include("metrs_transitions.typ")
]

== Poverty<sec:poverty>

#figure(
    image("hbai.svg"),
    caption: "Disposable Incomes")

#figure( caption: "Poverty summary")[
   #include("poverty_summary.typ")
]

#figure( caption: "Poverty Transitions, using Equivalised BHC Incomes")[
   #include("poverty_transitions.typ")
]

== Inequality<sec:inequality>

#figure(image( "lorenz_curve.svg"), caption:"Lorenz Curves")

#figure( caption: "Inequality Summary")[#include( "inequality_summary.typ")]


== Income Tax<sec:income-tax>

#figure(
    image("taxable_graph.svg"),
    caption: "Taxable Incomes")


#figure( caption: "SFC Behavioural Correction")[
   #include("sfc.typ")
]

// == Budget Constraints<sec:budget-constraints>
//
//
// #figure(
//    image("bcp.svg"),
//    caption: [This is a Budget Constraint.])
//
== Run Settings<sec:run-settings>

#figure( caption: "Key Run Assumptions")[#include( "run_settings_summary.typ")]

