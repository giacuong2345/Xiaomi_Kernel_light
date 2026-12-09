# The Xiaomi millet sources live out-of-tree (vendor/xiaomi/kernel_modules/mihw)
# and are not part of this repository. Only descend into them if present so
# the kernel builds standalone (e.g. on GitHub Actions).
ifneq ($(wildcard $(srctree)/../vendor/xiaomi/kernel_modules/mihw/Makefile),)
obj-$(CONFIG_MILLET)                       += ../../../vendor/xiaomi/kernel_modules/mihw/
endif
