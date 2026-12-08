module MicroVisualisations
#=

TODO pdfs of individual tables are messed up; add directory of outputs, add BCs.

Thread safety: see the note at the top of graphics-generation.jl. In short,
always pass the axis to Makie calls, render through RENDER_LOCK, and never
change the results or summary data passed in.
=#
using ZipFile

using Colors
using DataFrames
using DataStructures
using Format
using CairoMakie
using Random
using StatsBase
using PrettyTables
using Typstry

using ScottishTaxBenefitModel

using ScottishTaxBenefitModel.BCCalcs
using ScottishTaxBenefitModel.Definitions
using ScottishTaxBenefitModel.ExampleHelpers
using ScottishTaxBenefitModel.ExampleHouseholdGetter
using ScottishTaxBenefitModel.GeneralTaxComponents
using ScottishTaxBenefitModel.ModelHousehold
# using ScottishTaxBenefitModel.HTMLLibs

using ScottishTaxBenefitModel.Monitor
using ScottishTaxBenefitModel.Results
using ScottishTaxBenefitModel.Runner
using ScottishTaxBenefitModel.RunSettings
using ScottishTaxBenefitModel.SimplePovertyCounts
using ScottishTaxBenefitModel.SingleHouseholdCalculations
using ScottishTaxBenefitModel.STBOutput
using ScottishTaxBenefitModel.STBParameters
using ScottishTaxBenefitModel.Utils
using ScottishTaxBenefitModel.Weighting

export
    AVAILABLE_GRAPHS,
    AVAILABLE_OTHER_ITEMS,
    AVAILABLE_TABLES,
    MV_HTML,
    MV_TYPST,
    construct_images,
    construct_tables,
    dump_images,
    dump_tables,
    format_headline_numbers,
    run_settings_to_df

const MICRO_DIR      = joinpath(dirname(pathof(MicroVisualisations)),".." )

struct OneEntry
    data
    description :: String
    formats :: Vector{String}
end

include( "misc-constants.jl")
include( "tables-common.jl")
include( "standard-formats.jl")

include( "summary-dataframe-conversions.jl")
include( "html-tables.jl")
include( "typst-tables.jl")

include( "table-generation.jl")
include( "graphics-generation.jl")
include( "other-formats-generation.jl")

#=
Write everything (except BCs.. ) into a working directory, generate PDFs of the typst bits create a zipfile of everything.
@return path to the zipfile and working directory
TODO: pdfs of individual tables are messed up; add directory of outputs, add BCs.
=#
function phunpackify(
    settings::Settings,
    graphics :: NamedTuple,
    typst_tables :: NamedTuple,
    html_tables :: NamedTuple,
    summary::NamedTuple )::Tuple
    outdir = isnothing( settings.output_dir) ? tempdir() : settings.output_dir
    path = joinpath( outdir, basiccensor( settings.run_name ), randstring(30))
    mkpath( path )
    # chdir( path )
    STBOutput.dump_summaries( path, settings, summary )
    dump_images( path, graphics )
    dump_tables( path, typst_tables, MV_TYPST())
    dump_tables( path, html_tables, MV_HTML())
    # each table to pdf via typst
    for (k,v) in pairs( typst_tables )
        tpath = joinpath( path, "$(k).typ" )
        cmd = TypstCommand( ["compile", tpath] )
        run(cmd)
    end
    # big standard output file
    mainout = joinpath( path, "main-output.typ")
    cp( joinpath( MICRO_DIR, "typst", "standard-template.typ"), mainout, force=true )
    cmd = TypstCommand(["compile", mainout] )
    run(cmd)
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
    return path, zippath
end

function __init__()
    CairoMakie.activate!(type = "svg")
end 

end
