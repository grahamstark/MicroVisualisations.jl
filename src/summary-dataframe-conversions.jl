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
    println( "mr1.weights=$(mr1.weights) mean1=$mean1 METR_TABLE_BREAK_LABELS=$(METR_TABLE_BREAK_LABELS)")
    change = mr2.weights - mr1.weights
    # labels have a total we don't need
    df = DataFrame( Item=METR_TABLE_BREAK_LABELS[2:end-2], Before=mr1.weights, After=mr2.weights, Change=change)
    mchange = mean2 - mean1
    medchange = median2 - median1
    push!( df, (Item="Mean METR", Before=mean1, After=mean2, Change=mchange ))
    push!( df, (Item="Median METR", Before=median1, After=median2, Change=medchange ))

    return df
end

function ineq_dataframe( ineq1 :: NamedTuple, ineq2 :: NamedTuple )
    names = ["Gini", "Palma", "Atkinson(ϵ=0.5)", "Atkinson(ϵ=1)", "Atkinson(ϵ=2)", "Hoover"]
    v1 = [
        ineq1.all_inequality.gini, 
        ineq1.all_inequality.palma, 
        ineq1.positives_inequality.atkinson[2], 
        ineq1.positives_inequality.atkinson[4], 
        ineq1.positives_inequality.atkinson[8], 
        ineq1.all_inequality.hoover] .* 100
    v2 = [
        ineq2.all_inequality.gini, 
        ineq2.all_inequality.palma, 
        ineq2.positives_inequality.atkinson[2], 
        ineq2.positives_inequality.atkinson[4], 
        ineq2.positives_inequality.atkinson[8], 
        ineq2.all_inequality.hoover] .* 100
    diff = v2 - v1
    return DataFrame( Item=names, Before=v1, After=v2, Change=diff)
end

function pov_dataframe( 
    pov1 :: NamedTuple, 
    pov2 :: NamedTuple, 
    ch1 :: GroupPoverty, 
    ch2 :: GroupPoverty )
    println( "got child poverty[1] as $(ch1)")            
    names = ["Headcount (All)", "Child Poverty", "Gap", "Poverty Severity", "Watts", "Sen", "Shorrocks"]
    # child povs already %s ..
    v1 = [
        pov1.all_poverty.headcount, 
        ch1.prop, 
        pov1.all_poverty.gap, 
        pov1.all_poverty.foster_greer_thorbecke[5], 
        pov1.positives_poverty.watts, 
        pov1.positives_poverty.sen, 
        pov1.all_poverty.shorrocks]  .* 100
    v2 = [
        pov2.all_poverty.headcount, 
        ch2.prop, 
        pov2.all_poverty.gap, 
        pov2.all_poverty.foster_greer_thorbecke[5], 
        pov2.positives_poverty.watts, 
        pov2.positives_poverty.sen, 
        pov2.all_poverty.shorrocks]  .* 100
    diff = v2 - v1    
    return DataFrame( Item=names, Before=v1, After=v2, Change=diff)
end

"""
FIXME 33:98 supposed to be begin/end of calculated values: CHECK THESE CONSTANTLY
"""
function detailed_cost_dataframe( inc1 :: DataFrame, inc2 :: DataFrame )
    i1 = collect(values(inc1[1,33:98])) ./ 1_000_000
    c1 = collect(values(inc1[2,33:98])) ./ 1_000
    i2 = collect(values(inc2[1,33:98])) ./ 1_000_000
    c2 = collect(values(inc2[2,33:98])) ./ 1000 # fixme parameterise 98
    dc = c2 - c1
    di = i2 - i1
    names = pretty.(collect((keys(inc1[end,33:98]))))
    return  DataFrame(
        "Item" => names,
        "Values(After) £m" => i1,
        "Counts(Before) 000s" => c1,
        "Amounts(After) £m" => i2,
        "Counts(After) 000s" => c2,
        "∇ £M" => di,
        "∇ Count" => dc)
end
