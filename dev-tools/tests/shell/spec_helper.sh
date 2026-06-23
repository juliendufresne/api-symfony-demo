# shellcheck shell=bash

# Defining variables and functions here will affect all specfiles.
set -eu

# This callback function will be invoked only once before loading specfiles.
spec_helper_precheck() {
  minimum_version '0.28.1'
}

# This callback function will be invoked after a specfile has been loaded.
spec_helper_loaded() {
  :
}

# This callback function will be invoked after core modules has been loaded.
spec_helper_configure() {
  :
}
