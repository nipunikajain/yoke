# yoke — cross-agent harness template. The targets live in harness/yoke.mk (prefixed yoke-).
# These short names are aliases for this template; a project may replace this file and keep
# only the include line.
include harness/yoke.mk

.PHONY: setup check doctor new
setup: yoke-setup
check: yoke-check
doctor: yoke-doctor
new: yoke-new
