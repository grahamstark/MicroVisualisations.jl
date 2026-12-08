#=
Typst renderers for the table types, using PrettyTables.
=#

const TYPST_NO_BORDERS = TypstTableBorders(
        top_line="0pt",
        header_line = "0pt",
        merged_header_cell_line = "0pt",
        middle_line = "0pt",
        bottom_line = "0pt",
        left_line = "0pt",
        center_line = "0pt",
        right_line = "0pt" )

const TYPST_TABLE_FORMAT = TypstTableFormat(borders=TYPST_NO_BORDERS, vertical_lines_at_data_columns= :none)

function typst_std_table_style( pts )
    return TypstTableStyle( table=["text-align"=>"horizon" ], column_label=["text-fill"=>"black", "fill" => "gray"] )
end

"""
Typst cell highlighter for a transition table: `numcols` is the size of the
fixed-up table, `sevcols` Typst colours for the text in each row/column.
"""
function make_highlighter( numcols::Integer, sevcols::Vector )::Function
    function f_tablebody( h, data, row, col )::Vector{Pair{String,String}}
        d = Pair{String,String}[]
        bgcolour = if (col <= 2) || (row <= 2 ) # label cols
            rgbstr( BG_WHITE )
        elseif (col == numcols) || (row == numcols) || (col == row) # diags and rows
            rgbstr( BG_NEUTRAL )
        elseif row > col
            rgbstr( BG_WORSEN )
        else
            rgbstr( BG_IMPROVE )
        end
        push!(d, "fill" => bgcolour)
        colour = if(row == numcols) && (col == numcols) # overal total LHS
            rgbstr( BG_BLACK )
        elseif(row == 1) || (col==1) # before/after
            rgbstr( BG_BLACK )
        elseif row in [2,numcols] # bottom col totals and top 2nd labels from col colour
            sevcols[col]
        else
            sevcols[row]
        end
        push!(d, "text-fill" => colour )
        if(col == 1) || (row == 1)
            push!(d, "text-style"=> "italic")
        end
        return d
    end
    return f_tablebody
end

"Font size and label-column width for a table of `n` rows or columns."
function typst_sizes( n; widths=("20%","15%","12%") )
    return n < 7 ? ("9pt", widths[1]) : n < 12 ? ("7pt", widths[2]) : ("5pt", widths[3])
end

function render( t :: TransitionTable, ::MV_TYPST )::String
    df = fixup_transitions_matrix( t.df )
    nrows, ncols = size(df)
    pts, labwidth = typst_sizes( nrows )
    sevcols = rgb2typ.(bad_to_good_pallette( ncols ))
    body_hl = TypstHighlighter( (data, r, c)->true, make_highlighter( nrows, sevcols ) )
    io = IOBuffer()
    pretty_table(io, df;
        backend=:typst,
        merge_column_label_cells = :auto,
        column_labels=fill("",nrows), # turn off labels
        data_column_widths=[2=>labwidth],
        table_format=TYPST_TABLE_FORMAT,
        highlighters = [body_hl],
        style=typst_std_table_style( pts ),
        formatters=[crosstab_fm] )
    return String(take!(io))
end

"""
The Typst version leaves out the last column (total transfer), for space.
"""
function render( t :: GainLoseTable, ::MV_TYPST; cell_prec=0 )::String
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

    function typst_gainlose( h, data, r, c )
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
        push!(d, "text-fill" => colour)
        if r == nrows
            push!(d, "fill" => "gray")
        elseif c >= ncols - 3
            push!(d, "fill" => "silver")
        end
        if(c == 1) || (r== nrows)
            push!(d, "text-weight" => "bold")
        end
        return d
    end

    hgainlose = TypstHighlighter( (data, r, c)->true,  typst_gainlose )
    pts, _ = typst_sizes( ncols; widths=("16%","12%","10%") )
    io = IOBuffer()
    pretty_table(
        io, gl[!,1:end-1];
        backend = :typst,
        formatters=[fm_gl],
        data_column_widths = [1=>"25%"],
        highlighters = [hgainlose],
        column_labels=gl_column_labels( names(gl)[1:end-1]),
        alignment=[:l,fill(:r,ncols-2)...],
        table_format=TYPST_TABLE_FORMAT,
        style=typst_std_table_style( pts ),
        title = t.title )
    return String(take!(io))
end

function render( t :: ComparisonTable, ::MV_TYPST )::String
    df = DataFrame( t )
    # typst named colo[u]rs: https://typst.app/docs/reference/visualize/color/
    function typst_df( h, data, r, c )
        d = Pair{String,String}["text-fill" =>
            (c == 4 ? change_colour( data[r,c], t.up_is_good[r]; good="olive", bad="maroon" ) : "black")]
        c == 1 && push!(d, "text-weight" => "bold")
        return d
    end
    io = IOBuffer()
    pretty_table(
        io,
        df;
        backend = :typst,
        formatters=[comparison_formatter( t.prec )],
        data_column_widths = [1=>"30%"],
        highlighters = [TypstHighlighter((data, r, c)->true, typst_df )],
        column_labels=["","Before","After","Change"],
        alignment=[:l,:r,:r,:r],
        table_format=TYPST_TABLE_FORMAT,
        style=typst_std_table_style( "10pt" ),
        source_notes = t.note ) # a note under the table; as a caption it becomes a separately numbered table
    return String(take!(io))
end

function render( t :: LabelledTable, ::MV_TYPST )::String
    ncols = size( t.df, 2 )
    hl = TypstHighlighter((data, r, c)->c==1,  ["text-weight"=>"bold"] )
    io = IOBuffer()
    pretty_table( io, t.df,
        backend = :typst,
        formatters=[labelled_formatter( t.prec )],
        table_format=  TYPST_TABLE_FORMAT,
        column_labels = t.column_labels,
        style=typst_std_table_style("8pt"),
        data_column_widths = [1=>"20%"],
        alignment=[:l,fill(:r,ncols-1)...],
        highlighters = [hl],
        source_notes = t.note )
    return String( take!( io ))
end

"""
A string like:

    #block( fill:rgb("#d1e7dd"), inset: 8pt, radius: 4pt, [ In total, your changes raise £#text( rgb("#2E8B57"), weight:"bold", "1,945" )m.] )
"""
function render( t :: OverallCost, ::MV_TYPST ) :: String
    d = t.net_revenue
    background = BG_NEUTRAL
    textcol = hex(NEUTRAL_COLOUR)
    extra = ""
    change_str = "In total, your changes cost less than £1m"
    change_val = ""
    if abs(d) > 1
        change_val = f0(abs(d))
        extra = "m."
        if d > 0
            textcol = hex(GOOD_COLOUR)
            change_str = "In total, your changes raise £"
            background = BG_IMPROVE
        else
            textcol = hex(BAD_COLOUR)
            background = BG_WORSEN
            change_str = "In total, your changes cost £"
        end
    end
    msg = " $change_str#text( rgb(\"#$(textcol)\"), weight:\"bold\", \"$(change_val)\" )$extra"
    return "#block( fill:rgb(\"$background\"), inset: 8pt, radius: 4pt, [$msg] )"
end

function render( t :: BudgetConstraintTable, ::MV_TYPST )::String
    io = IOBuffer()
    pretty_table(
        io,
        t.df[!,[:label,:gross,:net,:mr]];
        backend = :typst,
        formatters=[bc_formatter( 4, [1] )],
        style=typst_std_table_style("8pt"),
        table_format=TYPST_TABLE_FORMAT,
        column_labels = ["ID", "Earnings £pw","Net Income £pw", "METR"],
        alignment=fill(:r,4),
        title = t.title )
    return String(take!(io))
end
