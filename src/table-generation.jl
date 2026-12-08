


function format_costs_table(
    incs1 :: DataFrame,
    incs2 :: DataFrame,
    format::AllFormats )::String
    df = costs_dataframe( incs1, incs2 )
    nrows, ncols = size(df)
    # HACK - extra Wealth col at the end which may or may not appear, so...
    up_is_good=COST_UP_GOOD[1:nrows]
    return format_std_short_costs( df, format; up_is_good=up_is_good, prec=0)
    # return format_std_short_costs( df, prec=0, up_is_good=up_is_good,
    #    caption="Tax Liabilities and Benefit Entitlements, £m pa, 2025/26" )
end

"""
Footnote for the measures (marked †) that are computed only on households with
a positive income in every run. `s` is one entry of `summary.inequality` or
`summary.poverty`; the subset is the same in every run, so either will do.
"""
function positives_note( s :: NamedTuple )::String
    return "† Computed on the households with a positive income in every run. " *
        "This leaves out $(fc(s.household_count_excluded_from_positives)) sample households, " *
        "representing $(fc(s.people_excluded_from_positives)) people."
end

function format_ineq_table(
    ineq1 :: NamedTuple,
    ineq2 :: NamedTuple,
    format::AllFormats )::String
    df = ineq_dataframe( ineq1, ineq2 )
    up_is_good = fill( -1, 6 )
    return format_std_short_costs(
        df,
        format,
        prec=2,
        up_is_good=up_is_good,
        caption=positives_note( ineq1 ))
end

function format_pov_transitions( df :: DataFrame, format::AllFormats )::String
    dfm = fixup_transitions_matrix( df )
    return format_crosstab(dfm, format )
end



function format_mr_transitions( df :: DataFrame, format::AllFormats )::String
    dfm = cleanup_mr_crosstab( df ) # bad -> good for MRs
    dfm = fixup_transitions_matrix( dfm )
    return format_crosstab(dfm, format )
end

function format_pov_table(
    pov1 :: NamedTuple,
    pov2 :: NamedTuple,
    ch1  :: GroupPoverty,
    ch2  :: GroupPoverty,
    format::AllFormats )::String
    df = pov_dataframe( pov1, pov2, ch1, ch2 )
    up_is_good = fill( -1, 7 )
    return format_std_short_costs( df, format; up_is_good=up_is_good, prec=2, caption=positives_note( pov1 ))
end

function format_gain_lose_table_v2( gl :: NamedTuple, format::AllFormats )::String
    lose = Format.format(gl.losers, commas=true, precision=0)
    gain = Format.format(gl.gainers, commas=true, precision=0)
    nc = Format.format(gl.nc, commas=true, precision=0)
    losepct = md_format(100*gl.losers/gl.popn)
    gainpct = md_format(100*gl.gainers/gl.popn)
    ncpct = md_format(100*gl.nc/gl.popn)
    df = DataFrame(
        labels = ["Gainers", "Losers", "Unchanged"],
        counts = [gain, lose, nc ],
        pct = [gainpct, losepct, ncpct]
        )
    # caption = "Individuals living in households where net income has risen, fallen, or stayed the same respectively."
    return labelled_frame_to_table( df, format; labels = ["","",""] )
end

function format_mr_table( mr1, mr2, format::AllFormats )::String
    df = mr_dataframe( mr1.hist, mr2.hist, mr1.mean, mr2.mean, mr1.median, mr2.median )
    n = size(df)[1]
    return labelled_frame_to_table(
        df,
        format;
        prec=0 )
end

function run_settings_to_df( settings::Settings)::DataFrame
    df = DataFrame( name=fill("",0), value=fill( "",0 ))
    pov_line_str = if settings.poverty_line_source == pl_from_settings
        "Poverty Line Set to : $(fpw( settings.poverty_line)) pw"
    else
        ""
    end
    push!( df, ["ScotBen version", "$(string(pkgversion(ScottishTaxBenefitModel)))"] )
    push!( df, ["Incomes uprated to", "$(settings.to_y) q$(settings.to_q)"] )
    push!( df, ["Income Type Used for Poverty/Inequality/Decile Graphs", "$(INEQ_INCOME_MEASURE_STRS[settings.ineq_income_measure])"] )
    push!( df, ["Income Type used for Gain-Lose tables", "$(INEQ_INCOME_MEASURE_STRS[settings.ineq_income_measure])"])
    push!( df, ["Populations weighed to", "$(settings.weighting_target_year)"] )
    push!( df, ["Poverty Line", "$(POVERTY_LINE_SOURCE_STRS[settings.poverty_line_source])** $(pov_line_str)"])
    push!( df, ["Means-Tested Benefits Phase in assumption", "$(MT_ROUTING_STRS[settings.means_tested_routing])"] )
    push!( df, ["Disability Benefits Phase in assumption", "Scottish System 100% phased in."])
    push!( df, ["Dodgy Means-Tested Benefits takeup corrections applied", "$(settings.do_dodgy_takeup_corrections)"] );
    return df
end

function format_run_settings_summary( settings :: Settings, format::AllFormats )::String
    return labelled_frame_to_table(run_settings_to_df( settings ), format )
end

function format_detailed_costs( incs1::DataFrame, incs2::DataFrame, format::AllFormats )::String
    df = detailed_cost_dataframe( incs1, incs2 )
    return labelled_frame_to_table( df, format; prec=0 )
end

"""
The tables `construct_tables` makes.
"""
const AVAILABLE_TABLES = OrderedDict([
    :overall_cost_table => "One Line entry showing the net costs of your reform",
    :costs_table => "Short Table with headline costs of your reform",
    :hhtype_gl => "Gain Lose Table By Household Size (counts of individuals)",
    :ten_gl => "Gain Lose Table By Tenure (counts of individuals)",
    :dec_gl => "Gain Lose Table By Income Decile (counts of individuals)",
    :children_gl => "Gain Lose Table By Number of Children in the Household (counts of individuals)",
    :reg_gl => "Gain Lose Table By Region (counts of individuals)",
    :sfc => "Table describing our SFC correction",
    :gain_lose_summary => "Short text summary of numbers of gainers and losers",
    :inequality_summary => "Short textual summary of our standard inequality measures.",
    :metrs_table => "Summary table of our Marginal Rate estimates (if available).",
    :metrs_transitions => "Transitions table from our Marginal Rate estimates (if available).",
    :poverty_summary => "Short Table with headline poverty measures",
    :poverty_transitions => "Poverty transitions table: numbers moving between poverty states.",
    :run_settings_summary => "Highlights from the run settings",
    :detailed_costs => "Huge dump of all incomes and case counts from the run."])

"""
A Named Tuple with all the formatted outputs (except the budget constraints).
FIXME: should recover if any table here is not actually constructed e.g. MR tables.
"""
function construct_tables( settings::Settings, results::NamedTuple, summary::NamedTuple, format::AllFormats )::NamedTuple
    return (;
        overall_cost_table = OneEntry(
            format_overall_cost( # x
                summary.income_summary[1],
                summary.income_summary[2],
                format ),
            "One Line entry showing the net costs of your reform",
            ["pdf", "typst", "html"] ),
        costs_table = OneEntry(
            format_costs_table( # x
                summary.income_summary[1],
                summary.income_summary[2],
                format ),
            "Short Table with headline costs of your reform",
            ["pdf", "typst", "html"] ),
        hhtype_gl = OneEntry(
            format_gain_lose("By Household Size",summary.gain_lose[2].hhtype_gl, format ), # x
            "Gain Lose Table By Household Size (counts of individuals)",
            ["pdf", "typst", "html"] ),
        ten_gl = OneEntry(
            format_gain_lose("By Tenure Type",summary.gain_lose[2].ten_gl, format ),
            "Gain Lose Table By Tenure (counts of individuals)",
            ["pdf", "typst", "html"] ),
        dec_gl = OneEntry(
            format_gain_lose("By Decile",summary.gain_lose[2].dec_gl, format ),
            "Gain Lose Table By Income Decile (counts of individuals)",
            ["pdf", "typst", "html"] ),
        children_gl = OneEntry(
            format_gain_lose("By Numbers of Children",summary.gain_lose[2].children_gl, format ),
            "Gain Lose Table By Number of Children in the Household (counts of individuals)",
            ["pdf", "typst", "html"]),
        reg_gl = OneEntry(
            format_gain_lose("By Region",summary.gain_lose[2].reg_gl, format ),
            "Gain Lose Table By Region (counts of individuals)",
            ["pdf", "typst", "html"]),
        sfc = OneEntry(
            format_sfc("SFC Behavioral Corrections", results.behavioural_results[2], format), # x
            "Table describing our SFC correction",
            ["pdf", "typst", "html"]),

        gain_lose_summary = OneEntry(
            format_gain_lose_table_v2( summary.gain_lose[2], format ), # x
            "Short text summary of numbers of gainers and losers",
            ["pdf", "typst", "html"]),
        # println( io, "<h2>Format HH Summary</h2>\n", format_hh_summary( hh ))
        inequality_summary = OneEntry(
            format_ineq_table( # x
                summary.inequality[1],
                summary.inequality[2],
                format),
            "Short textual summary of our standard inequality measures.",
            ["pdf", "typst", "html"]),
        metrs_table = OneEntry(
            format_mr_table( summary.metrs[1], summary.metrs[2], format ),
            "Summary table of our Marginal Rate estimates (if available).",
            ["pdf", "typst", "html"]),

        metrs_transitions = OneEntry(
            format_mr_transitions( summary.metrs[2].transmat_df, format ), # x
            "Transitions table from our Marginal Rate estimates (if available).",
            ["pdf", "typst", "html"]),
        poverty_summary = OneEntry(
            format_pov_table( summary.poverty[1], # x
                summary.poverty[2],
                summary.child_poverty[1],
                summary.child_poverty[2],
                format),
            "Short Table with headline poverty measures",
            ["pdf", "typst", "html"]),
        poverty_transitions = OneEntry(
            format_pov_transitions( summary.povtrans_matrix_df[2], format), # x
            "Poverty transitions table: numbers moving between poverty states.",
            ["pdf", "typst", "html"]),
        run_settings_summary = OneEntry(
            format_run_settings_summary( settings, format ), # x
            "Highlights from the run settings",
            ["pdf", "typst", "html"]),
        detailed_costs = OneEntry(
            format_detailed_costs( # x
                summary.income_summary[1],
                summary.income_summary[2],
                format),
            "Huge dump of all incomes and case counts from the run.",
            ["pdf", "typst", "html"])
        )
end

function dump_tables( dir::String, tabs :: NamedTuple, format::AllFormats)
    ext = to_ext( format )
    for (k,v) in pairs( tabs )
        @debug "dump_tables: writing $k"
        open(joinpath( dir, "$(k).$(ext)"), "w") do io
            println( io, v.data )
        end
    end
end
