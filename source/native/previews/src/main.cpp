// Bootstrap adapted from SkyHorizon3/SKSE-Example-Plugin (GPL-3.0).
#include "GameData.h"
#include "Hooks.h"
#include "InputHook.h"
#include "MenuDialogs.h"
#include "Plugin.h"
#include "PresetRuntime.h"
#include "PreviewTextures.h"
#include "Runtime.h"
#include "Scaleform.h"
#include "Settings.h"
#include "compat/NativeMessageBox.h"

void MessageHandler(SKSE::MessagingInterface::Message* a_message)
{
	switch (a_message->type) {
	case SKSE::MessagingInterface::kPreLoadGame:
	case SKSE::MessagingInterface::kNewGame:
		openrm::dialogs::Cancel();
		openrm::compat::ClearMessageBoxes();
		openrm::presets::ResetRuntime(true);
		openrm::presets::PrepareForLoad();
		break;
	case SKSE::MessagingInterface::kDataLoaded:
		{
			const auto textures = openrm::PreviewTextures::GetSingleton();
			if (textures->Initialized()) {
				return;
			}
			openrm::hooks::MenuWatch::Register();
			openrm::presets::InitializeRuntime(openrm::game::LoadAsset);
			textures->Initialize(openrm::game::GetHeadPartCatalog(), openrm::Settings::Load(openrm::game::GetIniPath()));
			openrm::hooks::Install();
			textures->StartWorker();
		}
		break;
	default:
		break;
	}
}

SKSE_PLUGIN_VERSION = []() {
	SKSE::PluginVersionData v;
	v.PluginName(Plugin::NAME);
	v.PluginVersion(Plugin::VERSION);
	v.AuthorName("OpenRaceMenu contributors; template by SkyHorizon");
	openrm::AddressLibraryMetadata(v);
	return v;
}();

SKSE_PLUGIN_LOAD(const SKSE::LoadInterface* a_skse)
{
	if (!openrm::SupportedRuntime(a_skse)) {
		return false;
	}

	SKSE::Init(a_skse);

	SKSE::log::info("Game version : {}", a_skse->RuntimeVersion().string());

	openrm::input::Install();
	openrm::PreviewTextures::GetSingleton()->SetCacheDirectory(openrm::game::GetDirectory() / "Data/textures/interface/openrm/cache");

	return SKSE::GetScaleformInterface()->Register(openrm::scaleform::Register, "OpenRaceMenuPreviews") &&
	       SKSE::GetMessagingInterface()->RegisterListener(MessageHandler);
}
