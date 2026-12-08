#=

Constants and functions shared between all formats of table we support

=#

"Output format: HTML tables (Bootstrap classes)."
struct MV_HTML end
"Output format: Typst tables."
struct MV_TYPST end
const AllFormats = Union{MV_HTML,MV_TYPST}
to_ext( ::MV_HTML)="html"
to_ext( ::MV_TYPST)="typ"

const DEFAULT_FONT = "Liberation Sans Narrow" # "Urbanist"

# colo[u]rs for cell backgrounds, borrowed from standard Bootstrap 5.
const BG_WHITE = "#ffffff"
const BG_BLACK = "#000000"
const BG_NEUTRAL = "#e2e3e5" # Bootstrap 5 secondary
const BG_WORSEN = "#f8d7da" # danger
const BG_IMPROVE = "#d1e7dd" # success

const GOOD_COLOUR = colorant"seagreen"
const BAD_COLOUR = colorant"firebrick"
const NEUTRAL_COLOUR = colorant"black"


const MR_UP_GOOD = [
    0, # "Less than zero"
    1, # "Zero"
    0, # "0.01-9.99"
    0, # "10-19.99"
    0, # "20-29.99"
    0, # "30-39.99"
    0, # "40-49.99"
    0, # "50-59.99"
    0, # "60-69.99"
    0, # "70-79.99"
    0, # "80-89.99"
    0, # "90-99.99"
    -1, # "100"
    -1, # "Above 100"
    -1, # mean
    -1] # median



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

const COST_UP_GOOD = [1,1,1,1,1,-1,-1,-1,-1,-1,-1,-1,1]

"""
midstring("hello",7) -> ["","","","hello","","",""] - for filling labels in crosstabs.
"""
function midstring(s,len)
    l1 = len÷2
    l2 = len - l1 - 1
    r = [fill("",l1)...,s,fill("",l2)...]
    return r
end

const GL_RENAMES = Dict([
    "population"=>"Population, 000s",
    "avch" => "Avg. Change £pw",
    "pct_change"=> "% Change",
    "total_transfer" => "Total Transfer £m p.a"] )

"""
last 4 cols in a gain-lose table, retaining the rest
"""
function gl_rename_cols( colnames )
    n = length( colnames )
    newnames = fill("",n)
    for c in 2:n
        newnames[c] = get( GL_RENAMES, colnames[c], colnames[c])
    end
    return newnames
end

"""
Typst colo[u]r string from a css colo[u]r e.g.:

rgbstr( "#cc0823") -> "rgb( 80%, 3%, 14%)"
"""
function rgbstr( hex :: String )::String

    function topct( x )
        format(100*(parse( Int, x; base=16) / 255),precision=0)
    end

    r = topct(hex[2:3])
    g = topct( hex[4:5])
    b = topct( hex[6:7])
    return "rgb( $(r)%, $(g)%, $(b)%)"
end

function rgb2typ( r :: RGB )::String
    fpc(x)=format(x*100,precision=0)*"%"
    return "rgb( $(fpc(r.r)), $(fpc(r.g)), $(fpc(r.b)) )"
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

"""
* delete 'not computed' row and col - 1st data col (2nd overall) & 1st row
* delete 'less than 0' col at end if it's all zeros
* check the sums of the last-but-one row&col
"""
function cleanup_mr_crosstab(dfc :: AbstractDataFrame )
    df = deepcopy(dfc)
    # delete 'not computed' row and col - 1st data col (2nd overall) & 1st row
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

"""
Green->Red pallette In Julia Color.jl RGBs
"""
good_to_bad_pallette( num_grades :: Integer )::Vector = range( GOOD_COLOUR, stop=BAD_COLOUR, length=num_grades )

"""
Red->Green pallette In Julia Color.jl RGBs
"""
bad_to_good_pallette( num_grades :: Integer )::Vector = range( BAD_COLOUR, stop=GOOD_COLOUR, length=num_grades )

