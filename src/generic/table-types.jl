#=
Table data: what a table says, with no formatting. The renderers in
html-tables.jl and typst-tables.jl decide how it looks.
=#

"""
    ComparisonTable( items, before, after; up_is_good, prec=2, note="" )

One row per item, with its value before and after a change; the change is
worked out when rendered. `up_is_good[i]` is `1` if a rise in row `i` is an
improvement (shown in green), `-1` if a fall is, and `0` if neither. `note` is
printed under the table.
"""
struct ComparisonTable
    items :: Vector{String}
    before :: Vector{Float64}
    after :: Vector{Float64}
    up_is_good :: Vector{Int}
    prec :: Int
    note :: String
    function ComparisonTable(
        items :: AbstractVector,
        before :: AbstractVector,
        after :: AbstractVector;
        up_is_good :: AbstractVector = zeros( Int, length( items )),
        prec :: Integer = 2,
        note :: AbstractString = "" )
        n = length( items )
        (length( before ) == n && length( after ) == n && length( up_is_good ) == n) ||
            throw( DimensionMismatch( "ComparisonTable: $n items, $(length(before)) before values, $(length(after)) after values and $(length(up_is_good)) up_is_good entries" ))
        all( in((-1,0,1)), up_is_good ) ||
            throw( ArgumentError( "up_is_good entries must be -1, 0 or 1; got $up_is_good" ))
        new( string.( items ), before, after, up_is_good, prec, note )
    end
end

changes( t :: ComparisonTable ) = t.after .- t.before

"""
`t` without the rows that are zero both before and after. `up_is_good` is
filtered with the rows, so it stays lined up with them.
"""
function drop_zero_rows( t :: ComparisonTable )::ComparisonTable
    keep = (abs.( t.before ) .>= ZERO_TOL) .| (abs.( t.after ) .>= ZERO_TOL)
    return ComparisonTable( t.items[keep], t.before[keep], t.after[keep];
        up_is_good=t.up_is_good[keep], prec=t.prec, note=t.note )
end

function DataFrames.DataFrame( t :: ComparisonTable )
    return DataFrame( Item=t.items, Before=t.before, After=t.after, Change=changes( t ))
end

"""
    GainLoseTable( title, df )

Counts of gainers and losers by some characteristic. `df` has this layout:

* column 1: the row labels (strings);
* then one column of counts per band of gain or loss;
* then four columns: population, average change, % change, total transfer.

The last row is the total. Column names are used as the headings, with
`population`, `avch`, `pct_change` and `total_transfer` given nicer names.
"""
struct GainLoseTable
    title :: String
    df :: DataFrame
    function GainLoseTable( title :: AbstractString, df :: DataFrame )
        size( df, 2 ) >= 6 ||
            throw( ArgumentError( "a gain-lose table needs a label column, at least one count column and 4 summary columns; got $(size(df,2)) columns" ))
        eltype( df[!,1] ) <: AbstractString ||
            throw( ArgumentError( "the first column of a gain-lose table must hold the row labels as strings; got $(eltype(df[!,1]))" ))
        new( title, df )
    end
end

const GL_RENAMES = Dict([
    "population"=>"Population, 000s",
    "avch" => "Avg. Change £pw",
    "pct_change"=> "% Change",
    "total_transfer" => "Total Transfer £m p.a"] )

"""
Column headings for a gain-lose table: blank over the labels, and nicer
names for the summary columns.
"""
function gl_column_labels( colnames )
    n = length( colnames )
    newnames = fill("",n)
    for c in 2:n
        newnames[c] = get( GL_RENAMES, colnames[c], colnames[c])
    end
    return newnames
end

"""
    TransitionTable( df )

A square table of numbers moving between states before and after a change,
such as poverty or marginal-rate bands. Column 1 holds the row labels (the
state before); the other columns are the states after, in the same order,
from worst to best. The last row and column are totals. Cells below the
diagonal are shaded as worse, above as better.
"""
struct TransitionTable
    df :: DataFrame
    function TransitionTable( df :: DataFrame )
        nrows, ncols = size( df )
        ncols == nrows + 1 ||
            throw( ArgumentError( "a transition table needs a label column and a square block of numbers; got $nrows rows and $ncols columns" ))
        new( df )
    end
end

"""
This adds columns for 'before' on the left and 'after' and a row at the top for 'after' to make it a wee bit easier to format using PrettyTables.
"""
function fixup_transitions_matrix( indf :: DataFrame )::DataFrame
    df = copy( indf )
    nrows, ncols = size( df )
    labels = names(df)
    insertcols!(df,1,:l1=>midstring("Before",nrows))
    pushfirst!(df, ["", "", labels[2:end]...]; promote=true)
    pushfirst!(df, midstring( "After", nrows+2 ); promote=true)
    return df
end

# for prettytables
function crosstab_fm(v, r, c)
    return if c in [1,2] || r in [1,2]
        v
    elseif v == 0
        "-"
    else
        Format.format(v, precision=0, commas=true)
    end
end

"""
    LabelledTable( df; prec=2, column_labels=nothing, note="" )

A catch-all: labels in column 1, numbers (shown to `prec` places) or strings in
the rest. `column_labels` defaults to the column names, prettified, with a
blank over the labels.
"""
struct LabelledTable
    df :: DataFrame
    prec :: Int
    column_labels :: Vector{String}
    note :: String
    function LabelledTable( df :: DataFrame; prec :: Integer = 2, column_labels = nothing, note :: AbstractString = "" )
        labels = isnothing( column_labels ) ? ["", pretty.( names( df )[2:end] )...] : string.( column_labels )
        length( labels ) == size( df, 2 ) ||
            throw( ArgumentError( "$(length(labels)) column labels for $(size(df,2)) columns" ))
        new( df, prec, labels, note )
    end
end

"""
    OverallCost( net_revenue )

A one-line message on the overall cost of a change. `net_revenue` is in £m:
positive if the change raises money, negative if it costs money.
"""
struct OverallCost
    net_revenue :: Float64
end

"""
    BudgetConstraintTable( title, df )

The points of a budget constraint. `df` needs columns `label`, `gross`,
`net` and `mr` (the marginal rate, in %), and for HTML also `cap`,
`reduction` and `breakdown` (HTML describing the point).
"""
struct BudgetConstraintTable
    title :: String
    df :: DataFrame
    function BudgetConstraintTable( title :: AbstractString, df :: DataFrame )
        need = ["label", "gross", "net", "mr"]
        missingcols = setdiff( need, names( df ))
        isempty( missingcols ) ||
            throw( ArgumentError( "budget constraint table is missing columns $missingcols" ))
        new( title, df )
    end
end
