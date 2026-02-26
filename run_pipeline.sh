#!/usr/bin/env bash
set -e

export R_CONFIG_ACTIVE=production

Rscript -e "targets::tar_make(ai_factory_report)"
