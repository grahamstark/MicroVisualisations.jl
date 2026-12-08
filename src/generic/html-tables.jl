#=
HTML renderers for the table types, using PrettyTables. The classes are
Bootstrap 5's.
=#

# FIXME as far as I can see PrettyTables actually does nothing with this.
const HTML_TABLE_FORMAT = HtmlTableFormat(css="border-collapse:collapse")

"""
HTML cell highlighter for a transition table: `numcols` is the size of the
fixed-up table, `sevcols` css colours for the text in each row/column.
"""
function html_make_highlighter( numcols :: Integer, sevcols::Vector )::Function
    function f_tablebody( h, data, row, col )::Vector{Pair{String,String}}
        d = Pair{String,String}[]
        bgcolour = if (col <= 2) || (row <= 2 ) # label cols
            BG_WHITE
        elseif (col == numcols) || (row == numcols) || (col == row) # diags and rows
            BG_NEUTRAL
        elseif row > col
            BG_WORSEN
        else
            BG_IMPROVE
        end
        push!(d, "background" => bgcolour)
        colour = if(row == numcols) && (col == numcols) # overal total LHS
            BG_BLACK
        elseif(row == 2 && col == numcols) || (col == 2 && row == numcols) # totals cells in black
            BG_BLACK
        elseif(row == 1) || (col==1)
            BG_BLACK
        elseif row in [2,numcols] # bottom col totals and top 2nd labels from col colour
            sevcols[col]
        else
            sevcols[row]
        end
        push!(d, "color" => colour )
        if(col == 1) || (row == 1)
            push!(d, "font-style"=> "italic")
        elseif (col in [2,numcols]) || (row in [2,numcols]) # bold row & col headers
            push!(d, "font-weight" => "bold")
        end
        return d
    end
    return f_tablebody
end

function render( t :: TransitionTable, ::MV_HTML )::String
    df = fixup_transitions_matrix( t.df )
    numcols = size( df )[1]
    sevcols = "#".*hex.(bad_to_good_pallette( numcols ))
    body_hl = HtmlHighlighter( (data, r, c)-> true, html_make_highlighter(numcols,sevcols))
    io = IOBuffer()
    pretty_table(io, df;
        backend=:html,
        stand_alone = false,
        table_class = "table table-sm table-borderless",
        column_labels = fill( "", numcols ), # turn off labels
        table_format = HTML_TABLE_FORMAT,
        highlighters = [body_hl],
        formatters=[crosstab_fm] )
    return String(take!(io))
end

function render( t :: GainLoseTable, ::MV_HTML; cell_prec=0 )::String
    gl = t.df
    nrows, ncols = size( gl )

    function fm_gl(v, r, c)
        return if c == 1
            v
        elseif v == 0
            "-"
        elseif (c <= ncols - 3) || (c == ncols)
            Format.format(v, precision=cell_prec, commas=true)
        else
            Format.format(v, precision=2, commas=true)
        end
    end

    # grey totals & rhs cols, red/green change cols
    function html_gainlose( h, data, r, c )
        d = Pair{String,String}[]
        colour = if c == 1
            "blue"
        elseif c >= ncols - 2
            if data[r,c] < -0.1
                "maroon"
            elseif data[r,c] > 0.1
                "olive"
            else
                "black"
            end
        else
            "black"
        end
        push!(d, "color" => colour)
        if r == nrows
            push!(d, "background" => BG_NEUTRAL)
        elseif c >= ncols - 3
            push!(d, "background" => "#eee")
        end
        if(c == 1) || (r== nrows)
            push!(d, "font-weight" => "bold")
        end
        return d
    end

    hgainlose = HtmlHighlighter( (data, r, c)->true,  html_gainlose )
    io = IOBuffer()
    pretty_table(
        io, gl;
        backend = :html,
        formatters=[fm_gl],
        table_class = "table table-sm",
        highlighters = [hgainlose],
        column_labels=gl_column_labels( names(gl)),
        alignment=[:l,fill(:r,ncols-1)...],
        table_format=HTML_TABLE_FORMAT,
        title = t.title )
    return String(take!(io))
end

"""
css colour for the change in row `r` of a comparison table: green for an
improvement, red for a worsening.
"""
function change_colour( change :: Real, up_is_good :: Integer; good="darkgreen", bad="darkred", neutral="black" )
    s = sign( change ) * up_is_good
    return s > 0 ? good : s < 0 ? bad : neutral
end

"Formatter for the numbers in a comparison table: `-` for zero, `+` on rises."
function comparison_formatter( prec )
    return function(v, r, c)
        c == 1 && return v
        abs(v) < ZERO_TOL && return "-"
        s = Format.format(v, precision=prec, commas=true)
        return (c == 4) && (v > 0) ? "+$(s)" : s
    end
end

function render( t :: ComparisonTable, ::MV_HTML )::String
    df = DataFrame( t )
    function html_costs( h, data, r, c )
        d = Pair{String,String}["color" => (c == 4 ? change_colour( data[r,c], t.up_is_good[r] ) : "black")]
        c == 1 && push!(d, "font-weight" => "bold")
        return d
    end
    io = IOBuffer()
    pretty_table(
        io, df;
        backend = :html,
        formatters=[comparison_formatter( t.prec )],
        table_class = "table table-sm",
        highlighters = [HtmlHighlighter((data, r, c)->true, html_costs )],
        column_labels=["","Before","After","Change"],
        alignment=[:l,:r,:r,:r],
        table_format=HTML_TABLE_FORMAT,
        source_notes = t.note )
    return String(take!(io))
end

"Formatter for labelled tables: numbers to `prec` places, anything else as is."
function labelled_formatter( prec )
    return function(v, r, c)
        return if (c == 1) || (! (typeof(v) <: Number ))
            v
        else
            Format.format(v, precision=prec, commas=true)
        end
    end
end

function render( t :: LabelledTable, ::MV_HTML )::String
    ncols = size( t.df, 2 )
    hl = HtmlHighlighter((data, r, c)->c==1,  ["font-weight"=>"bold"] )
    io = IOBuffer()
    pretty_table( io, t.df,
        backend = :html,
        formatters=[labelled_formatter( t.prec )],
        table_class = "table table-sm",
        table_format=HTML_TABLE_FORMAT,
        column_labels = t.column_labels,
        alignment=[:l,fill(:r,ncols-1)...],
        highlighters = [hl],
        source_notes = t.note )
    return String( take!( io ))
end

function render( t :: OverallCost, ::MV_HTML ) :: String
    d = t.net_revenue
    colour = "alert-info"
    extra = ""
    change_str = "In total, your changes cost less than £1m"
    change_val = ""
    if abs(d) > 1
        change_val = f0(abs(d))
        extra = "m."
        if d > 0
            colour = "alert-success"
            change_str = "In total, your changes raise £"
        else
            colour = "alert-danger"
            change_str = "In total, your changes cost £"
        end
    end
    return "<div class='alert $colour'>$change_str<strong>$change_val</strong>$extra</div>"
end

"Formatter for budget constraint tables; `mrcol` is the marginal rate column."
function bc_formatter( mrcol, labelcols )
    return function(v, r, c)
        return if c in labelcols
            v
        elseif c == mrcol
            abs(v) > 4000 ? "Discontinuity" : Format.format(v, precision=3, commas=false)
        else
            Format.format(v, precision=2, commas=true)
        end
    end
end

function render( t :: BudgetConstraintTable, ::MV_HTML )::String
    # ids must be unique on the page, which may show several budget constraints
    tableid = randstring(8)
    function add_hidden_to_label( lab :: AbstractString, row :: Int )::String
        id = "bc-$(tableid)-$(row)"
        return "<button class='btn btn-primary' type='button' data-bs-toggle='collapse' data-bs-target='#$(id)' aria-expanded='false' aria-controls='collapseExample'>More Detail</button><div class='collapse' id='$id'><div class='card card-body'>$(lab)</div></div>"
    end
    bc = t.df[!,[:label,:gross,:net,:mr,:cap,:reduction]] # a copy, so we don't change the caller's data
    bc.breakdown = add_hidden_to_label.( t.df.breakdown, 1:size(bc,1) )
    io = IOBuffer()
    pretty_table(
        io,
        bc;
        backend = :html,
        formatters=[bc_formatter( 4, [1,7] )],
        allow_html_in_cells=true,
        table_class="table table-sm table-striped table-responsive",
        column_labels = ["ID", "Earnings &pound;pw","Net Income AHC &pound;pw", "METR", "Benefit Cap", "Benefits Reduced By", "Breakdown"],
        alignment=[fill(:r,6)...,:l],
        title = t.title )
    return String(take!(io))
end
