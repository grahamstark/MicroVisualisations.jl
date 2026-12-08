#=
ScotBen output -> Generic table types. This is the only place that knows
ScotBen's column names, the layout of its summaries and its labels.
=#

const COST_ITEMS = [
    :income_tax,
    :national_insurance,
    :employers_ni,
    :scottish_income_tax,
    :local_taxes,
    :total_benefits,
    :means_tested_bens,
    :legacy_mtbs,
    :universal_credit,
    :non_means_tested_bens,
    :sickness_illness,
    :scottish_benefits,
    :other_tax]

const COST_LABELS = [
    "Total Income Tax",
    "Employee's National Insurance",
    "Employer's National Insurance",
    "Scottish Income Tax",
    "Domestic Local Taxes",
    "Total Benefit Spending",
    "All Means Tested Benefits",
    "Legacy Means-Tested Benefits",
    "Universal Credit",
    "Non Means Tested Benefits",
    "Disability, Sickness-Related Benefits",
    "Scottish Benefits",
    "Wealth Taxes" ]

"For each cost item, is a rise good (more revenue) or bad (more spending)?"
const COST_UP_GOOD = [1,1,1,1,1,-1,-1,-1,-1,-1,-1,-1,1]

"""
The overall net cost from two income summaries, leaving out employers' NI,
in £m: positive if the reform raises money.
"""
function overall_cost( incs1 :: DataFrame, incs2 :: DataFrame )::OverallCost
    n1 = incs1[1,:net_cost] - incs1[1,:employers_ni]
    n2 = incs2[1,:net_cost] - incs2[1,:employers_ni]
    return OverallCost( (n1 - n2) / 1_000_000 )
end

"""
Headline taxes and benefits, £m pa, before and after. Items that are zero in
both runs are left out.
"""
function costs_table( incs1 :: DataFrame, incs2 :: DataFrame )::ComparisonTable
    pre = [Float64( incs1[1,c] ) for c in COST_ITEMS] ./ 1_000_000
    post = [Float64( incs2[1,c] ) for c in COST_ITEMS] ./ 1_000_000
    t = ComparisonTable( COST_LABELS, pre, post; up_is_good=COST_UP_GOOD, prec=0 )
    return Generic.drop_zero_rows( t )
end

"""
A gain-lose table from one of ScotBen's (e.g. `summary.gain_lose[2].ten_gl`),
with its row labels prettified.
"""
function gain_lose_table( title :: String, gl :: DataFrame )::GainLoseTable
    gl = copy( gl ) # so we don't change the caller's data
    gl[!,1] = Utils.pretty.( gl[!,1] )
    return GainLoseTable( title, gl )
end

"Counts and percentages of gainers, losers and the unchanged."
function gain_lose_summary( gl :: NamedTuple )::LabelledTable
    fmt(v) = Format.format(v, commas=true, precision=0)
    pct(v) = Format.format(100*v/gl.popn, precision=2)
    df = DataFrame(
        labels = ["Gainers", "Losers", "Unchanged"],
        counts = fmt.( [gl.gainers, gl.losers, gl.nc] ),
        pct = pct.( [gl.gainers, gl.losers, gl.nc] ))
    return LabelledTable( df; column_labels = ["","",""] )
end

"""
The value of a measure computed for each of several parameter values (an
Atkinson index for each ε, an FGT index for each α), for parameter `p`.
Throws if `p` wasn't one of the values computed, rather than silently picking
the wrong entry if the defaults change.
"""
function measure_at( values :: AbstractVector, params :: AbstractVector, p :: Real; what="parameter" )
    i = findfirst( x -> x ≈ p, params )
    isnothing(i) && throw(ArgumentError("$what $p wasn't computed; the values available are $params"))
    return values[i]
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

"""
Inequality measures, ×100. The Atkinson indices are computed on the
households with positive income in every run (see
PovertyAndInequalityMeasures.positive_in_all), so are marked †.
"""
function inequality_table( ineq1 :: NamedTuple, ineq2 :: NamedTuple )::ComparisonTable
    names = ["Gini", "Palma", "Atkinson(ϵ=0.5)†", "Atkinson(ϵ=1)†", "Atkinson(ϵ=2)†", "Hoover"]
    function ineqs( ineq )
        pos = ineq.positives_inequality
        atk(e) = measure_at( pos.atkinson, pos.atkinson_es, e; what="Atkinson ε" )
        return [
            ineq.all_inequality.gini,
            ineq.all_inequality.palma,
            atk(0.5),
            atk(1.0),
            atk(2.0),
            ineq.all_inequality.hoover] .* 100
    end
    return ComparisonTable( names, ineqs( ineq1 ), ineqs( ineq2 );
        up_is_good=fill( -1, length( names )), prec=2, note=positives_note( ineq1 ))
end

"""
Poverty measures, ×100. Watts and Sen are computed on the households with
positive income in every run, so are marked †.
"""
function poverty_table(
    pov1 :: NamedTuple,
    pov2 :: NamedTuple,
    ch1 :: GroupPoverty,
    ch2 :: GroupPoverty )::ComparisonTable
    names = ["Headcount (All)", "Child Poverty", "Gap", "Poverty Severity", "Watts†", "Sen†", "Shorrocks"]
    function povs( pov, ch )
        allp = pov.all_poverty
        return [
            allp.headcount,
            ch.prop,
            allp.gap,
            # poverty severity is FGT with α = 2
            measure_at( allp.foster_greer_thorbecke, allp.fgt_alphas, 2.0; what="FGT α" ),
            pov.positives_poverty.watts,
            pov.positives_poverty.sen,
            allp.shorrocks] .* 100
    end
    return ComparisonTable( names, povs( pov1, ch1 ), povs( pov2, ch2 );
        up_is_good=fill( -1, length( names )), prec=2, note=positives_note( pov1 ))
end

"METR counts by band, and mean and median METRs, before and after."
function mr_dataframe( mr1::Histogram, mr2::Histogram, mean1::Real, mean2 :: Real, median1::Real, median2 :: Real ) :: DataFrame
    change = mr2.weights - mr1.weights
    # labels have a total we don't need
    df = DataFrame( Item=METR_TABLE_BREAK_LABELS[2:end-2], Before=mr1.weights, After=mr2.weights, Change=change)
    push!( df, (Item="Mean METR", Before=mean1, After=mean2, Change=mean2 - mean1 ))
    push!( df, (Item="Median METR", Before=median1, After=median2, Change=median2 - median1 ))
    return df
end

function metrs_table( mr1 :: NamedTuple, mr2 :: NamedTuple )::LabelledTable
    df = mr_dataframe( mr1.hist, mr2.hist, mr1.mean, mr2.mean, mr1.median, mr2.median )
    return LabelledTable( df; prec=0 )
end

"""
ScotBen's METR transition matrix, in the order the transition tables expect:

* delete 'not computed' row and col - 1st data col (2nd overall) & 1st row
* delete 'less than 0' col at end if it's all zeros
* check the sums of the last-but-one row&col
"""
function cleanup_mr_crosstab(dfc :: AbstractDataFrame )
    df = deepcopy(dfc)
    ncsum = df[1,end] # total not computed - save before we delete
    select!(df,Not(2))
    deleteat!(df,1)
    l = size(df)[2]
    # optionally delete 'less than 0' row and col at end if they're all zeros:
    # check the row total and the column total
    if (df[end-1,end] == 0) && (df[end,end-1] == 0)
        select!(df,Not(l-1))
        deleteat!(df,l-2)
    end
    # recalculate the overall total since 'not calculated' row is now dropped
    df[end,end] -= ncsum;
    df
end

metrs_transitions( df :: DataFrame )::TransitionTable = TransitionTable( cleanup_mr_crosstab( df ))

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

run_settings_table( settings :: Settings )::LabelledTable = LabelledTable( run_settings_to_df( settings ))

"""
Every income item (each `Income` in ScotBen's `Incomes` module) from two
income summaries: amounts in £m pa and counts in 000s, before and after, and
the changes. Items that are zero in both runs are left out.

Columns are picked by name, not position, so adding an income item to ScotBen
doesn't silently shift the table.
"""
function detailed_cost_dataframe( inc1 :: DataFrame, inc2 :: DataFrame )
    cols = [Symbol(i) for i in instances( ScottishTaxBenefitModel.Incomes.Income )]
    i1 = collect(Float64, inc1[1,cols]) ./ 1_000_000
    c1 = collect(Float64, inc1[2,cols]) ./ 1_000
    i2 = collect(Float64, inc2[1,cols]) ./ 1_000_000
    c2 = collect(Float64, inc2[2,cols]) ./ 1_000
    nonzero = (i1 .!= 0) .| (i2 .!= 0) .| (c1 .!= 0) .| (c2 .!= 0)
    return  DataFrame(
        "Item" => Utils.pretty.(string.(cols[nonzero])),
        "Amounts(Before) £m" => i1[nonzero],
        "Counts(Before) 000s" => c1[nonzero],
        "Amounts(After) £m" => i2[nonzero],
        "Counts(After) 000s" => c2[nonzero],
        "∇ £M" => (i2 - i1)[nonzero],
        "∇ Count" => (c2 - c1)[nonzero])
end

detailed_costs_table( inc1 :: DataFrame, inc2 :: DataFrame )::LabelledTable =
    LabelledTable( detailed_cost_dataframe( inc1, inc2 ); prec=0 )

"""
The SFC's behavioural correction to income tax, by taxable income: a table
laid out by ScotBen's `SFCBehavioural`, so rendered here rather than in `Generic`.
"""
struct SFCTable
    title :: String
    df :: DataFrame
end

function sfc_table( title :: String, sf :: DataFrame )::SFCTable
    sf = copy( sf ) # so we don't change the caller's data
    sf[!,1] = Utils.pretty.( sf[!,1] )
    return SFCTable( title, sf )
end

const SFC_COLUMN_LABELS = [[
    "Taxable Income",
    "Tie Rate",
    "AETR Rate",
    "Num People",
    "Static Baseline",
    "Static Reform",
    "Static Change",
    "Intensive Change",
    "Extensive Change",
    "Total Behavioural Change",
    "SFC Change",
    "Behavioural Offset"],
    ["£pa","","", "",MultiColumn(7,"£m pa"),"%"]]

function sfc_fm(v, r,c)
    return if c <= 3
        v
    elseif c == 4
        Format.format(float(v), precision=0, commas=true)
    elseif c <= 11
        Format.format(v/1_000_000, precision=0, commas=true)
    else
        Format.format(float(v), precision=2, commas=true)
    end
end

function Generic.render( t :: SFCTable, ::MV_HTML )::String
    # change columns (7 on) red if negative, green if positive
    sfc_colour( h, data, r, c ) = ["color" => Generic.change_colour( data[r,c], 1 )]
    h7 = HtmlHighlighter( (data, r, c)->(c >= 7), sfc_colour )
    ht = HtmlHighlighter( (data, r, c)->(r >= 7), ["font-weight"=>"bold", "color"=>"black", "background"=>"#ddddff"] )
    io = IOBuffer()
    pretty_table(
        io,
        t.df;
        backend = :html,
        formatters=[sfc_fm],
        alignment=[:l,fill(:r,11)...],
        highlighters = [ht,h7],
        table_class="table table-sm table-striped table-responsive",
        title = t.title,
        column_labels=SFC_COLUMN_LABELS )
    return String(take!(io))
end

function Generic.render( t :: SFCTable, ::MV_TYPST )::String
    sfc_colour( h, data, r, c ) = ["text-fill" => Generic.change_colour( data[r,c], 1; good="olive", bad="maroon" )]
    h7 = TypstHighlighter( (data, r, c)->(c >= 7), sfc_colour )
    ht = TypstHighlighter( (data, r, c)->(r >= 7), ["text-weight"=>"bold", "text-fill"=>"black", "fill"=>Generic.rgbstr( Generic.BG_NEUTRAL)] )
    io = IOBuffer()
    pretty_table(
        io,
        t.df;
        backend = :typst,
        formatters=[sfc_fm],
        alignment=[:l,fill(:r,11)...],
        highlighters = [ht,h7],
        title = t.title,
        style=Generic.typst_std_table_style("10pt"),
        table_format=Generic.TYPST_TABLE_FORMAT,
        column_labels=SFC_COLUMN_LABELS )
    return String(take!(io))
end

"""
A budget constraint from `BCCalcs.makebc` as a table. Points are labelled A, B, ...
"""
function budget_constraint_table( title :: String, bc :: DataFrame )::BudgetConstraintTable
    df = DataFrame(
        label = BCCalcs.get_char_labels( size(bc,1) ),
        gross = bc.gross,
        net = bc.net,
        mr = bc.mr,
        cap = bc.cap,
        reduction = bc.reduction,
        breakdown = bc.simplelabel )
    return BudgetConstraintTable( title, df )
end
