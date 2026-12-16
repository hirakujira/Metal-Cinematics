CXX := clang++
CXXFLAGS := -O3 -std=c++20 -Wall -Wextra
FRAMEWORKS := -framework Foundation -framework Metal -framework ImageIO -framework CoreGraphics -framework CoreText

.PHONY: all
all: crystal
include scripts/crystal/build.mk

# Crystal 的獨立渲染包只帶本片的原始碼與素材。
ifneq ($(wildcard scripts/alpenglow/build.mk),)
all: alpenglow

build/check: src/common/check.cpp
	mkdir -p build
	$(CXX) $(CXXFLAGS) $< -o $@

include scripts/alpenglow/build.mk
endif
