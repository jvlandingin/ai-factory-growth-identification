#!/usr/bin/env bash
set -e

export R_CONFIG_ACTIVE=production

Rscript -e "targets::tar_make(company_universe_final)"
