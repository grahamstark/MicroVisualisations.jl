#=
Which tables and graphs can be made from a given run.

Some ScotBen output is optional: marginal rates only exist if
`settings.do_marginal_rates` was set, the SFC behavioural results only if
`settings.do_sfc_behavioural_changes` was, the taxable-income graph needs the
two tax systems, and most graphs need the results frames, not just the
summary. Each table and graph says what it needs; the checks look at the data
itself, not at the settings, since a run restored from disk may not match
the settings passed in.

Nothing is skipped because building it failed: a table either can't be
made from this run, and is left out, or it is made, and any error is thrown.
=#

"""
Everything from one ScotBen run that the tables and graphs are made from.
`results` (the frames from `do_one_run` or `STBOutput.restore_frames`) and
`systems` (the two `TaxBenefitSystem`s) may be `nothing`.
"""
struct RunOutput
    settings :: Settings
    results :: Union{Nothing,NamedTuple}
    summary :: NamedTuple
    systems :: Union{Nothing,AbstractVector}
end

has_results( o :: RunOutput ) = ! isnothing( o.results )

"""
The things an item can need, each with a check on a `RunOutput` and a
description used in error messages.
"""
const REQUIREMENTS = Dict{Symbol,Tuple{Function,String}}(
    :results => (has_results,
        "the results frames (the `results` argument)" ),
    :metrs => (o -> ! isempty( o.summary.metrs ),
        "marginal rates (run with `settings.do_marginal_rates = true`)" ),
    :sfc => (o -> has_results( o ) && length( o.results.behavioural_results ) >= 2,
        "SFC behavioural results (run with `settings.do_sfc_behavioural_changes = true`)" ),
    :systems => (o -> ! isnothing( o.systems ) && length( o.systems ) >= 2,
        "the two tax-benefit systems (the `sys` argument)" ))

"""
One table or graph: a description, what it needs from the run (keys of
`REQUIREMENTS`), and a function from a `RunOutput` to its data: a table type
or a `ChartGrid` from `Generic`.
"""
struct ItemSpec
    description :: String
    needs :: Vector{Symbol}
    build :: Function
    function ItemSpec( description, needs, build )
        for n in needs
            haskey( REQUIREMENTS, n ) || throw(ArgumentError("unknown requirement :$n"))
        end
        new( description, needs, build )
    end
end

"The requirements of `spec` that this run doesn't meet."
unmet( spec :: ItemSpec, o :: RunOutput ) = [n for n in spec.needs if ! REQUIREMENTS[n][1]( o )]

"The names in `registry` of the items that can be made from `o`, in order."
available_items( registry, o :: RunOutput ) = [k for (k,spec) in registry if isempty( unmet( spec, o ))]

"""
The names of the items to make. With `which = nothing`, every item that can
be made from this run. Otherwise `which` itself, after checking that each one
exists and can be made: if not, this throws, saying what's missing.
"""
function select_items( registry, o :: RunOutput, which )::Vector{Symbol}
    isnothing( which ) && return available_items( registry, o )
    for k in which
        haskey( registry, k ) ||
            throw(ArgumentError("there's no item :$k; the items are $(collect(keys(registry)))"))
        u = unmet( registry[k], o )
        isempty( u ) ||
            throw(ArgumentError(":$k can't be made from this run: it needs " *
                join( [REQUIREMENTS[n][2] for n in u], " and " )))
    end
    return collect( Symbol, which )
end

"A NamedTuple of `f(k)` for each name `k` in `ks`, in order."
named_map( f, ks ) = NamedTuple{Tuple( ks )}( Tuple( f( k ) for k in ks ))
