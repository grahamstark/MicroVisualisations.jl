#=
Writing rendered tables and figures to a directory, compiling a Typst report
from them, and zipping the lot.
=#

"""
Write each rendered table in `tabs` (a NamedTuple of `OneEntry`) to `dir` as
`<name>.<ext>`, the extension depending on `format`.
"""
function dump_tables( dir::String, tabs :: NamedTuple, format::AllFormats )
    ext = to_ext( format )
    for (k,v) in pairs( tabs )
        @debug "dump_tables: writing $k"
        open(joinpath( dir, "$(k).$(ext)"), "w") do io
            println( io, v.data )
        end
    end
end

"""
A Typst file defining `available`, the names of the items that were made, so
a report template can leave out the rest:

    #import "available.typ": available
    #if "metrs_table" in available [ ... ]
"""
function available_typst( names )::String
    quoted = ["\"$(n)\"" for n in names]
    # a Typst array of one needs a trailing comma: ("a",)
    arr = isempty( quoted ) ? "()" : "(" * join( quoted, ", " ) * ",)"
    return "#let available = $arr\n"
end

"""
    write_report( path; graphics, typst_tables, html_tables, template, compile_tables=true )

Into the directory `path`: write every figure as SVG and every table as Typst
and HTML; write `available.typ` listing what was written; copy `template` to
`main-output.typ` and compile it to PDF; then zip everything in `path`.
If `compile_tables`, each Typst table is also compiled to its own PDF.
Returns the path of the zip file.

Typst or zip failures throw.
"""
function write_report(
    path :: String;
    graphics :: NamedTuple,
    typst_tables :: NamedTuple,
    html_tables :: NamedTuple,
    template :: String,
    compile_tables :: Bool = true )::String
    mkpath( path )
    dump_images( path, graphics )
    dump_tables( path, typst_tables, MV_TYPST())
    dump_tables( path, html_tables, MV_HTML())
    names = [string.( keys( graphics ))..., string.( keys( typst_tables ))...]
    write( joinpath( path, "available.typ" ), available_typst( names ))
    if compile_tables
        for k in keys( typst_tables )
            run( TypstCommand( ["compile", joinpath( path, "$(k).typ" )] ))
        end
    end
    mainout = joinpath( path, "main-output.typ")
    cp( template, mainout, force=true )
    run( TypstCommand(["compile", mainout] ))
    zipname = "alloutput.zip"
    zippath = joinpath( path, zipname )
    z = ZipFile.Writer(zippath)
    try
        for fp in readdir( path; join=true )
            # skip the zip file itself, which `readdir` now lists, and any directories
            (basename(fp) == zipname || !isfile(fp)) && continue
            zf = ZipFile.addfile(z, basename(fp))
            write(zf, read(fp))
        end
    finally
        close(z)
    end
    return zippath
end
