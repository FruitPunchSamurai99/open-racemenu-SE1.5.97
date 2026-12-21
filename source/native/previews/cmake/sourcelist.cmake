# The static libraries list their own files in CMakeLists.txt.
set(sources ${sources}
	src/GameData.cpp
	src/Hooks.cpp
	src/InputHook.cpp
	src/MenuDialogs.cpp
	src/PresetActor.cpp
	src/PresetCapture.cpp
	src/PresetDescribe.cpp
	src/PresetPipeline.cpp
	src/PresetPrefetch.cpp
	src/PresetRuntime.cpp
	src/PresetScaleform.cpp
	src/PresetWorker.cpp
	src/PreviewTextures.cpp
	src/Scaleform.cpp
	src/compat/NativeMessageBox.cpp
	src/main.cpp
)
