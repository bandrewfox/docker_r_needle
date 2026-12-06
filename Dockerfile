# R image for exprdb's flask R server and its R sandbox: Seurat's image plus our packages.
#
# Reproducible in two layers:
# - Seurat's image is pinned by digest (it installs from live CRAN, so its tag alone would move).
# - our packages come from a fixed CRAN snapshot (the day before Seurat's image was pushed) and a
#   fixed Bioconductor release (the one Seurat's image sets, R_BIOC_VERSION).
# Still moving between builds: the Ubuntu packages (upgraded at each build, for security fixes) and
# the Bioconductor packages' patch versions (the release takes bug fixes, e.g. limma 4.0.0 ->
# 4.0.x). So the pin a user of the image needs is its digest; /opt/r_package_versions.tsv lists
# the R packages each build got (CI prints it).
#
# To move to a newer Seurat image: change the FROM digest, set CRAN_SNAPSHOT to the day before
# that image was pushed, and check R_BIOC_VERSION in it (docker run --rm <image> env).

# satijalab/seurat:6.0.1 (pushed 2026-11-30; rocker/r-ver:4.6.2, Ubuntu 26.04, Bioconductor 3.24)
FROM satijalab/seurat@sha256:663bcf4c07ee614eef580936d6e250e97368655e5250788214636b4d3ba5c3f0

ARG CRAN_SNAPSHOT=2026-11-29
ENV R_BIOC_VERSION=3.24

# Ubuntu security upgrades; pip for the flask image built on top (Flask, uwsgi)
RUN apt-get update && \
    apt-get upgrade -y && \
    apt-get install -y --no-install-recommends python3-pip python3-dev && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

# Fixed CRAN snapshot for every R user (not root's ~/.Rprofile: flask and the sandbox need it too).
# Appended after Seurat's own repos line, so it wins.
RUN echo "options(repos = c(CRAN = 'https://packagemanager.posit.co/cran/${CRAN_SNAPSHOT}'))" \
    >> "$(R RHOME)/etc/Rprofile.site"

# Our packages (packages.txt). pak, from Seurat's image, installs the system libraries they need
# and stops the build if any package fails. Bioconductor ones come from release R_BIOC_VERSION.
COPY packages.txt /tmp/packages.txt
RUN Rscript -e "pkgs <- setdiff(trimws(sub('#.*', '', readLines('/tmp/packages.txt'))), ''); \
    pak::pkg_install(pkgs, ask = FALSE, upgrade = FALSE)" && \
    rm -rf /root/.cache/R /var/lib/apt/lists/*

# Gene annotation held at Bioconductor 3.20 (org.*.eg.db 3.20.0, what the R 4.4 image had), over
# the 3.24 ones pak installed: 3.24 maps fewer Ensembl ids (the mitochondrial genes drop out)
# and renames some symbols (NCL -> NUCLEOLIN), so new imports would no longer match the loaded
# datasets. Moving to a newer annotation is its own decision (exprdb TODO.md). Checksums pinned;
# R downloads them (the image has no curl).
RUN cd /tmp && \
    for p in org.Hs.eg.db:8c36c3cde805cae99f1d391cf00aec8983f6d0b4fabd75e71aa8ef3f5d6ed3bf \
             org.Mm.eg.db:87cc0e4314771d1d09a54b67e4595cf138ff8c601204c45b7569438031198cf2 \
             org.Rn.eg.db:0148aba8d1dec53703df25fb40c2902c104c91b3dcb7c2daa7d3dae2b3102c01; do \
        f="${p%%:*}_3.20.0.tar.gz" && \
        Rscript -e "download.file('https://bioconductor.org/packages/3.20/data/annotation/src/contrib/$f', '$f', mode = 'wb', quiet = TRUE)" && \
        echo "${p#*:}  $f" | sha256sum -c - && \
        R CMD INSTALL "$f" && rm -f "$f" || exit 1; \
    done && \
    Rscript -e "for (p in c('org.Hs.eg.db','org.Mm.eg.db','org.Rn.eg.db')) stopifnot(packageVersion(p) == '3.20.0')"

# Every package must load, or the build fails (a missing one would otherwise only show up when a
# template that needs it runs); and rmarkdown needs pandoc
RUN Rscript -e "pkgs <- setdiff(trimws(sub('#.*', '', readLines('/tmp/packages.txt'))), ''); \
    ok <- vapply(pkgs, function(p) suppressWarnings(suppressPackageStartupMessages(requireNamespace(p, quietly = TRUE))), logical(1)); \
    if (!all(ok)) { message('Failed to load: ', paste(pkgs[!ok], collapse = ', ')); quit(status = 1) }; \
    stopifnot(rmarkdown::pandoc_available('1.12.3')); \
    cat('R', as.character(getRversion()), '/ Bioconductor', Sys.getenv('R_BIOC_VERSION'), '/ Seurat', as.character(packageVersion('Seurat')), '\n'); \
    ip <- installed.packages()[, c('Package', 'Version', 'LibPath')]; \
    write.table(ip[order(ip[, 'Package']), ], '/opt/r_package_versions.tsv', sep = '\t', quote = FALSE, row.names = FALSE)" && \
    rm -f /tmp/packages.txt

CMD ["R"]
