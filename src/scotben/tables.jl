#=
The tables made from a ScotBen run.
=#

"""
Every table, with what it needs from the run and how its data is made.
"""
const TABLES = OrderedDict{Symbol,ItemSpec}(
    :overall_cost_table => ItemSpec(
        "One Line entry showing the net costs of your reform", Symbol[],
        o -> overall_cost( o.summary.income_summary[1], o.summary.income_summary[2] )),
    :costs_table => ItemSpec(
        "Short Table with headline costs of your reform", Symbol[],
        o -> costs_table( o.summary.income_summary[1], o.summary.income_summary[2] )),
    :hhtype_gl => ItemSpec(
        "Gain Lose Table By Household Size (counts of individuals)", Symbol[],
        o -> gain_lose_table( "By Household Size", o.summary.gain_lose[2].hhtype_gl )),
    :ten_gl => ItemSpec(
        "Gain Lose Table By Tenure (counts of individuals)", Symbol[],
        o -> gain_lose_table( "By Tenure Type", o.summary.gain_lose[2].ten_gl )),
    :dec_gl => ItemSpec(
        "Gain Lose Table By Income Decile (counts of individuals)", Symbol[],
        o -> gain_lose_table( "By Decile", o.summary.gain_lose[2].dec_gl )),
    :children_gl => ItemSpec(
        "Gain Lose Table By Number of Children in the Household (counts of individuals)", Symbol[],
        o -> gain_lose_table( "By Numbers of Children", o.summary.gain_lose[2].children_gl )),
    :reg_gl => ItemSpec(
        "Gain Lose Table By Region (counts of individuals)", Symbol[],
        o -> gain_lose_table( "By Region", o.summary.gain_lose[2].reg_gl )),
    :sfc => ItemSpec(
        "Table describing our SFC correction", [:sfc],
        o -> sfc_table( "SFC Behavioral Corrections", o.results.behavioural_results[2] )),
    :gain_lose_summary => ItemSpec(
        "Short text summary of numbers of gainers and losers", Symbol[],
        o -> gain_lose_summary( o.summary.gain_lose[2] )),
    :inequality_summary => ItemSpec(
        "Short textual summary of our standard inequality measures.", Symbol[],
        o -> inequality_table( o.summary.inequality[1], o.summary.inequality[2] )),
    :metrs_table => ItemSpec(
        "Summary table of our Marginal Rate estimates.", [:metrs],
        o -> metrs_table( o.summary.metrs[1], o.summary.metrs[2] )),
    :metrs_transitions => ItemSpec(
        "Transitions table from our Marginal Rate estimates.", [:metrs],
        o -> metrs_transitions( o.summary.metrs[2].transmat_df )),
    :poverty_summary => ItemSpec(
        "Short Table with headline poverty measures", Symbol[],
        o -> poverty_table( o.summary.poverty[1], o.summary.poverty[2],
            o.summary.child_poverty[1], o.summary.child_poverty[2] )),
    :poverty_transitions => ItemSpec(
        "Poverty transitions table: numbers moving between poverty states.", Symbol[],
        o -> TransitionTable( o.summary.povtrans_matrix_df[2] )),
    :run_settings_summary => ItemSpec(
        "Highlights from the run settings", Symbol[],
        o -> run_settings_table( o.settings )),
    :detailed_costs => ItemSpec(
        "Huge dump of all incomes and case counts from the run.", Symbol[],
        o -> detailed_costs_table( o.summary.income_summary[1], o.summary.income_summary[2] )))

"""
Every table `construct_tables` can make, with a description. Which of them
are made depends on the run: see `available_tables`.
"""
const AVAILABLE_TABLES = OrderedDict( k => s.description for (k,s) in TABLES )

"""
    available_tables( settings, results, summary )::Vector{Symbol}

The tables that can be made from this run.
"""
available_tables( settings::Settings, results, summary::NamedTuple ) =
    available_items( TABLES, RunOutput( settings, results, summary, nothing ))

"""
    construct_table_data( settings, results, summary; which=nothing )::NamedTuple

The data for each table, as `Generic` table types, before any formatting.
See `construct_tables`.
"""
function construct_table_data( settings::Settings, results, summary::NamedTuple; which=nothing )::NamedTuple
    o = RunOutput( settings, results, summary, nothing )
    ks = select_items( TABLES, o, which )
    return named_map( k -> TABLES[k].build( o ), ks )
end

"""
    construct_tables( settings, results, summary, format; which=nothing )::NamedTuple

A NamedTuple of `OneEntry`, one per table, each holding the table rendered in
`format` (`MV_HTML()` or `MV_TYPST()`). The budget constraints aren't
included: see `format_bc`.

With `which = nothing`, every table this run can make: for example, there are
no METR tables unless the run computed marginal rates, and no SFC table
without the behavioural results. `results` may be `nothing`, leaving out the
tables that need it. `available_tables` lists what will be made.

With `which` a list of table names (keys of `AVAILABLE_TABLES`), exactly those
tables, in that order; this throws if any of them can't be made from this run.
"""
function construct_tables( settings::Settings, results, summary::NamedTuple, format::AllFormats; which=nothing )::NamedTuple
    data = construct_table_data( settings, results, summary; which )
    return named_map( keys( data )) do k
        OneEntry( render( data[k], format ), TABLES[k].description, ["pdf", "typst", "html"] )
    end
end

"""
The run settings as a table in `format`.
"""
format_run_settings_summary( settings :: Settings, format::AllFormats )::String =
    render( run_settings_table( settings ), format )

"""
A budget constraint from `BCCalcs.makebc` as a table in `format`.
"""
format_bc( title::String, bc::DataFrame, format::AllFormats )::String =
    render( budget_constraint_table( title, bc ), format )

"""
Strings, and HTML classes, for the headline numbers in
`summary.headline_figures[2]`. If the run has no marginal rates (ScotBen
then sets the METR figures to `nothing`), `median_metrs` and `mean_metrs`
are `nothing`.
"""
function format_headline_numbers( headlines :: NamedTuple )::NamedTuple
    metr( pre, post ) = (isnothing( pre ) || isnothing( post )) ? nothing :
        Generic.format_and_class_full( pre=pre, post=post, up_is_good=false, formatter=gf1 )
    fcf = Generic.format_and_class_full
    return (;
        gainers = gf0(headlines.gainers),
        losers = gf0(headlines.losers),
        no_change = gf0(headlines.no_change),
        median_metrs = metr( headlines.median_metr1, headlines.median_metr2 ),
        mean_metrs = metr( headlines.mean_metr1, headlines.mean_metr2 ),
        median_income = fcf( pre=headlines.median_income1, post=headlines.median_income2, up_is_good=true, formatter=fpw ),
        mean_income = fcf( pre=headlines.mean_income1, post=headlines.mean_income2, up_is_good=true, formatter=fpw ),
        benefits = fcf( pre=headlines.ben1, post=headlines.ben2, up_is_good=false, formatter=fm ),
        tax = fcf( pre=headlines.tax1, post=headlines.tax2, up_is_good=true, formatter=fm ),
        palma = fcf( pre=headlines.palma1*100, post=headlines.palma2*100, up_is_good=false, formatter=gf1 ),
        gini = fcf( pre=headlines.gini1*100, post=headlines.gini2*100, up_is_good=false, formatter=gf1 ),
        pov_headcount = fcf( pre=headlines.pov_headcount1*100, post=headlines.pov_headcount2*100, up_is_good=false, formatter=gf1 ),
        child_poverty = fcf( pre=headlines.child_poverty1*100, post=headlines.child_poverty2*100, up_is_good=false, formatter=gf1 ),
        net_cost = Generic.format_and_class_semi( headlines.net_cost; divisor=1_000_000, up_is_good=true, formatter=fm ),
        net_direct = Generic.format_and_class_semi( headlines.net_direct; divisor=1_000_000, up_is_good=true, formatter=fm ))
end
