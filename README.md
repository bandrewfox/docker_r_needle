# docker_r_needle

The R image for exprdb's flask R server and its R sandbox: `satijalab/seurat` plus the R packages
our templates use (`packages.txt`) and pip (for the flask image built on top).

Published to `ghcr.io/bandrewfox/docker_r_needle`. Until 2026-12 this repo was
`docker_bioconductor_3_10_extras_v3` (R 3.6.3, Bioconductor 3.10 on Debian 10); the old
images under that name stay pullable.

## What is pinned

- Seurat's image, by digest (`FROM` in the Dockerfile): it installs from live CRAN, so its tag
  alone would change under us.
- CRAN, by a Posit Package Manager snapshot date (`CRAN_SNAPSHOT`, the day before Seurat's image
  was pushed), for every R user (`Rprofile.site`).
- Bioconductor, by release (`R_BIOC_VERSION`, the one Seurat's image uses).

Still moving between builds: the Ubuntu packages (`apt-get upgrade` at each build, for security
fixes; so rebuild now and then even when nothing else changes) and the Bioconductor packages'
patch versions within the release (e.g. limma 4.0.0 -> 4.0.x). So a user of the image pins it by
digest, and each build's R package versions are in `/opt/r_package_versions.tsv` (CI prints them).

GitHub Actions in the workflow are pinned by commit, not by tag (a tag can be moved).

The build fails if a package does not install or does not load, or if pandoc is missing.

## Releasing a version

Tag by date. CI builds the tag, pushes `ghcr.io/bandrewfox/docker_r_needle:<tag>`, and prints a
Trivy scan (HIGH and CRITICAL with a fix) in the job log:

    git tag v2026.12.06
    git push origin v2026.12.06

A push to `main` builds `:main` (for trying out). exprdb's `conf/docker/flask/Dockerfile` names
the image it uses (`BASE_IMAGE`); move it to the new tag there.

## Building locally

    docker build -t docker_r_needle:test .
    docker run --rm -it docker_r_needle:test R

## Moving to a newer Seurat image

Change the `FROM` digest (`docker pull satijalab/seurat:<version>` prints it), set `CRAN_SNAPSHOT`
to the day before that image was pushed, and check `R_BIOC_VERSION` in it
(`docker run --rm satijalab/seurat:<version> env`). A new R or Bioconductor release can change
limma / edgeR results: compare a few real analyses before moving exprdb to it.
