#=
Writing everything from a run to a directory, with a PDF report.
=#

"""
    phunpackify( settings, graphics, typst_tables, html_tables, summary )::Tuple

Write everything (except budget constraints) into a new directory under
`settings.output_dir` (or the temp directory): the summaries, every figure
and table, PDFs of the Typst tables, and a PDF report made from
`typst/standard-template.typ`, which includes only the tables and figures
passed in. Then zip the lot.

Returns the directory and the path of the zip file.

TODO: pdfs of individual tables are messed up; add BCs.
"""
function phunpackify(
    settings::Settings,
    graphics :: NamedTuple,
    typst_tables :: NamedTuple,
    html_tables :: NamedTuple,
    summary::NamedTuple )::Tuple
    outdir = isnothing( settings.output_dir) ? tempdir() : settings.output_dir
    path = joinpath( outdir, basiccensor( settings.run_name ), randstring(30))
    mkpath( path )
    STBOutput.dump_summaries( path, settings, summary )
    zippath = write_report( path;
        graphics, typst_tables, html_tables,
        template=joinpath( MICRO_DIR, "typst", "standard-template.typ" ))
    return path, zippath
end
