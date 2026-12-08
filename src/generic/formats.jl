#=
Output formats, colours and number formatting shared by every table and chart.
=#

"Output format: HTML tables (Bootstrap classes)."
struct MV_HTML end
"Output format: Typst tables."
struct MV_TYPST end
const AllFormats = Union{MV_HTML,MV_TYPST}
to_ext( ::MV_HTML ) = "html"
to_ext( ::MV_TYPST ) = "typ"
"The name used for a format in `OneEntry.formats`."
format_name( ::MV_HTML ) = "html"
format_name( ::MV_TYPST ) = "typst"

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

# chart colours: before and after a change
const PRE_COLOURS = [(:lightsteelblue3, 0.5) (:lightslategray,0.5)]
const POST_COLOURS = [(:peachpuff, 0.5) (:peachpuff3,0.5)]
const PRE_COLOUR = (:lightsteelblue, 0.5)
const POST_COLOUR = (:gold2, 0.5)
const PRE_COLOUR_BOLD = (:darkblue, 1)
const POST_COLOUR_BOLD = (:darkorange, 1)

const CURRENCY = "£"

const ARROWS_3 = Dict([
    "nonsig"          => "&#x25CF;",
    "positive_strong" => "&#x21c8;",
    "positive_med"    => "&#x2191;",
    "positive_weak"   => "&#x21e1;",
    "negative_strong" => "&#x21ca;",
    "negative_med"    => "&#x2193;",
    "negative_weak"   => "&#x21e3;" ])

const ARROWS_1 = Dict([
    "nonsig"          => "",
    "positive_strong" => "<i class='bi bi-arrow-up-circle-fill'></i>",
    "positive_med"    => "<i class='bi bi-arrow-up-circle'></i>",
    "positive_weak"   => "<i class='bi bi-arrow-up'></i>",
    "negative_strong" => "<i class='bi bi-arrow-down-circle-fill'></i>",
    "negative_med"    => "<i class='bi bi-arrow-down-circle'></i>",
    "negative_weak"   => "<i class='bi bi-arrow-down'></i>" ])

"""
`isapprox(v, 0)` with no tolerance only matches an exact 0, so formatting
that wants to show "no change" uses this instead.
"""
const ZERO_TOL = 1e-8

"""
a_string_or_symbol_like_this => "A String Or Symbol Like This"
"""
function pretty( a )::String
    s = strip( lowercase( string( a )))
    s = replace( s, "_" => " " )
    return titlecase( s )
end

gf2(v) = Format.format(float(v), precision=2, commas=true)
gf1(v) = Format.format(float(v), precision=1, commas=true)
gf0(v) = Format.format(float(v), precision=0, commas=true)
f0( n :: Number ) :: String = Format.format(n, commas=true, precision=0 )
f2( n :: Number ) :: String = Format.format(n, commas=true, precision=2 )

function a_sign(v::Number)
    return if v < 0
        abs(float(v)), "-"
    else
        float(v), ""
    end
end

"£ millions: 1_234_567 -> £1mn"
function fm(v::Number)
    av, sign = a_sign(v)
    "$(sign)$(CURRENCY)"*format( av/1_000_000, commas=true, precision=0 )*"mn"
end

fp(v::Number) = format( v*100.0, precision=1 )*"%"
fc(v::Number) = format( float(v), precision=0, commas=true )

"£ per week, 2dp"
function fpw(v::Number)
    av, sign = a_sign(v)
    "$(sign)$(CURRENCY)"*format( av, precision=2, commas=true )
end

"£ per annum, 0dp"
function fpa(v::Number)
    av, sign = a_sign(v)
    "$(sign)$(CURRENCY)"*format( av, precision=0, commas=true )
end

"Thousands, for chart axes: [12000.0] -> [\"12k\"]"
gft(v::AbstractVector) = Format.format.(v./1000; precision=0, commas=true).*"k"

function fb(v::Number)
    if abs(v) < ZERO_TOL
        return "-"
    end
    format( float(v), precision=0, commas=true )
end

"""
midstring("hello",7) -> ["","","","hello","","",""] - for filling labels in crosstabs.
"""
function midstring(s,len)
    l1 = len÷2
    l2 = len - l1 - 1
    return [fill("",l1)...,s,fill("",l2)...]
end

"""
Typst colo[u]r string from a css colo[u]r e.g.:

rgbstr( "#cc0823") -> "rgb( 80%, 3%, 14%)"
"""
function rgbstr( hex :: String )::String
    topct( x ) = format(100*(parse( Int, x; base=16) / 255),precision=0)
    r = topct( hex[2:3] )
    g = topct( hex[4:5] )
    b = topct( hex[6:7] )
    return "rgb( $(r)%, $(g)%, $(b)%)"
end

function rgb2typ( r :: RGB )::String
    fpc(x)=format(x*100,precision=0)*"%"
    return "rgb( $(fpc(r.r)), $(fpc(r.g)), $(fpc(r.b)) )"
end

"""
Green->Red pallette In Julia Color.jl RGBs
"""
good_to_bad_pallette( num_grades :: Integer )::Vector = range( GOOD_COLOUR, stop=BAD_COLOUR, length=num_grades )

"""
Red->Green pallette In Julia Color.jl RGBs
"""
bad_to_good_pallette( num_grades :: Integer )::Vector = range( BAD_COLOUR, stop=GOOD_COLOUR, length=num_grades )

function format_and_class_semi( change :: Real; divisor=1.0, up_is_good=true, formatter=fpw ) :: NamedTuple
    num_str = formatter( change )
    unsigned_num_str = formatter( abs(change ))
    change /= divisor
    dch = up_is_good ? change : -change
    arrow = if change > 20.0
        "positive_strong"
    elseif change > 10.0
        "positive_med"
    elseif change > 0.01
        "positive_weak"
    elseif change < -20.0
        "negative_strong"
    elseif change < -10
        "negative_med"
    elseif change < -0.01
        "negative_weak"
    else
        "nonsig"
    end
    glclass = if dch > 0.01
        "text-success"
    elseif dch < -0.01
        "text-danger"
    else
        "text-body"
    end
    (; num_str, glclass, arrow, unsigned_num_str )
end

"""
given two numbers representing pre- and post-, produce a tuple with a bunch of things useful for making customised formatted strings:

* delta :
* pct_change :
* pre_str :
* post_str :
* pct_change_str :
* unsigned_pct_change_str :
* change_str :
* unsigned_change_str :
* glcolours :
* arrow

"""
function format_and_class_full(; pre::Number, post::Number, up_is_good :: Bool, formatter = gf2 )::NamedTuple
    delta = post - pre
    # a change from 0 has no % change: make it ±Inf so the arrows and colours
    # still show the direction, and print it as "n/a" below.
    pct_change = if abs(pre) >= ZERO_TOL
        100*delta / pre
    elseif abs(delta) >= ZERO_TOL
        copysign( Inf, delta )
    else
        0.0
    end
    pre_str = formatter( pre )
    post_str = formatter( post )
    pct_change_str,
    unsigned_pct_change_str,
    change_str,
    unsigned_change_str = if isinf(pct_change)
        "n/a",
        "n/a",
        formatter( delta ),
        formatter( abs( delta ))
    elseif abs(pct_change) > 0.01
        format( pct_change, precision=1 )*"%",
        format( abs(pct_change), precision=1 )*"%",
        formatter( delta ),
        formatter( abs( delta ))
    else
        "-",
        "-",
        "-",
        "-"
    end
    arrow = if pct_change > 20.0
        "positive_strong"
    elseif pct_change  > 10.0
         "positive_med"
    elseif pct_change  > 0.01
        "positive_weak"
    elseif pct_change  < -20.0
        "negative_strong"
    elseif pct_change  < -10
        "negative_med"
    elseif pct_change  < -0.01
        "negative_weak"
    else
        "nonsig"
    end
    dpc = up_is_good ? pct_change : -pct_change
    glcolours = if dpc > 0.01
        ["text-success", "#"*hex(GOOD_COLOUR)]
    elseif dpc < -0.01
        ["text-danger", "#"*hex(BAD_COLOUR)]
    else
        ["text-body", "#"*hex(NEUTRAL_COLOUR)]
    end
    return (;
                delta,
                pct_change,
                pre_str,
                post_str,
                pct_change_str,
                unsigned_pct_change_str,
                change_str,
                unsigned_change_str,
                glcolours,
                arrow
           )
end
