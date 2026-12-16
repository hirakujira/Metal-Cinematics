CRYSTAL_SCENE := $(addprefix src/crystal/,material.cpp matrix.cpp camera.cpp quartz.cpp cavern.cpp cleft.cpp hall.cpp stone.cpp karst.cpp gallery.cpp springs.cpp)
CRYSTAL_WATER := src/crystal/hydrology.cpp src/crystal/splash.cpp
CRYSTAL_HEADERS := src/common/math.hpp $(wildcard src/crystal/*.hpp)

.PHONY: crystal crystal-survey
crystal: build/crystal build/crystal-sound

build/crystal: src/crystal/render.mm $(CRYSTAL_SCENE) $(CRYSTAL_WATER) $(CRYSTAL_HEADERS)
	mkdir -p build
	$(CXX) $(CXXFLAGS) -fobjc-arc $(filter %.mm %.cpp,$^) $(FRAMEWORKS) -o $@

build/crystal-sound: src/crystal/sound.cpp src/crystal/music/score.cpp src/crystal/camera.cpp $(CRYSTAL_WATER) src/crystal/music/score.hpp $(CRYSTAL_HEADERS)
	mkdir -p build
	$(CXX) $(CXXFLAGS) $(filter %.cpp,$^) -o $@

# 三視圖直接使用場景網格和鏡頭軌跡，與影片的建置和輸出互相獨立。
crystal-survey: build/crystal-survey
	mkdir -p output/crystal
	build/crystal-survey output/crystal

build/crystal-survey: scripts/crystal/survey.mm scripts/crystal/survey.hpp scripts/crystal/survey-model.hpp $(CRYSTAL_SCENE) $(CRYSTAL_HEADERS)
	mkdir -p build
	$(CXX) $(CXXFLAGS) -Isrc/crystal -fobjc-arc $(filter %.mm %.cpp,$^) $(FRAMEWORKS) -o $@
