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

function extract_incs( d :: DataFrame, targets :: Vector{Symbol}, row = 1 ) :: Vector
    n = length( targets )[1]
    out = zeros(n)
    for i in 1:n
        out[i] = d[row, targets[i]]
    end
    return out
end
    
function f0( n :: Number ) :: String 
	format(n, commas=true, precision=0 )
	# , autoscale=:finance
end

function f2( n :: Number ) :: String 
	format(n, commas=true, precision=2 )
	# , autoscale=:finance
end

export costs_dataframe, mr_dataframe

function costs_dataframe(  incs1 :: DataFrame, incs2 :: DataFrame ) :: DataFrame
    pre = extract_incs( incs1, COST_ITEMS ) ./ 1_000_000
    post = extract_incs( incs2, COST_ITEMS ) ./ 1_000_000
    diff = post-pre
    d = DataFrame( Item=COST_LABELS, Before=pre, After=post, Change=diff )
    d = d[ (d.Before .!= 0) .| (d.After .!= 0),:]
    return d
end

function mr_dataframe( mr1::Histogram, mr2::Histogram, mean1::Real, mean2 :: Real, median1::Real, median2 :: Real ) :: DataFrame
    @debug "mr_dataframe" mr1.weights mean1 METR_TABLE_BREAK_LABELS
    change = mr2.weights - mr1.weights
    # labels have a total we don't need
    df = DataFrame( Item=METR_TABLE_BREAK_LABELS[2:end-2], Before=mr1.weights, After=mr2.weights, Change=change)
    mchange = mean2 - mean1
    medchange = median2 - median1
    push!( df, (Item="Mean METR", Before=mean1, After=mean2, Change=mchange ))
    push!( df, (Item="Median METR", Before=median1, After=median2, Change=medchange ))

    return df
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
Atkinson indices are computed on the households with positive income in every
run (see PovertyAndInequalityMeasures.positive_in_all), so are labelled as such.
"""
function ineq_dataframe( ineq1 :: NamedTuple, ineq2 :: NamedTuple )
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
    v1 = ineqs( ineq1 )
    v2 = ineqs( ineq2 )
    diff = v2 - v1
    return DataFrame( Item=names, Before=v1, After=v2, Change=diff)
end

function pov_dataframe( 
    pov1 :: NamedTuple, 
    pov2 :: NamedTuple, 
    ch1 :: GroupPoverty, 
    ch2 :: GroupPoverty )
    @debug "pov_dataframe" ch1
    # Watts and Sen are computed on the households with positive income in
    # every run, so are labelled as such.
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
    v1 = povs( pov1, ch1 )
    v2 = povs( pov2, ch2 )
    diff = v2 - v1    
    return DataFrame( Item=names, Before=v1, After=v2, Change=diff)
end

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
        "Item" => pretty.(string.(cols[nonzero])),
        "Amounts(Before) £m" => i1[nonzero],
        "Counts(Before) 000s" => c1[nonzero],
        "Amounts(After) £m" => i2[nonzero],
        "Counts(After) 000s" => c2[nonzero],
        "∇ £M" => (i2 - i1)[nonzero],
        "∇ Count" => (c2 - c1)[nonzero])
end
