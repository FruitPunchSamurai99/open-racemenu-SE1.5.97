#include "Hooks.h"
#include "MenuDialogs.h"
#include "PresetRuntime.h"
#include "PreviewTextures.h"

namespace openrm::hooks
{
	// RaceSexMenu::PostDisplay
	struct PostDisplay
	{
		static void thunk(RE::IMenu* a_menu)
		{
			func(a_menu);

			const auto movie = a_menu->uiMovie.get();
			const auto textures = PreviewTextures::GetSingleton();
			if (!movie || !textures->Initialized()) {
				return;
			}
			textures->ReleaseRetired();
			RE::GFxValue ready;
			if (!movie->GetVariable(&ready, "_root.OpenRaceMenu.ready") || !ready.IsBool() || !ready.GetBool()) {
				return;
			}
			presets::DisplayRuntime(movie);
			dialogs::Publish(movie);
			textures->PaintLookup(movie);
			textures->ThumbnailLookup(movie);
		}
		static inline REL::Relocation<decltype(thunk)> func;
		static constexpr std::size_t                   idx{ 0x6 };

		static void Install()
		{
			REL::Relocation<std::uintptr_t> table{ RE::VTABLE_RaceSexMenu[0] };
			func = table.write_vfunc(idx, thunk);

			SKSE::log::info("Hooked RaceSexMenu::PostDisplay");
		}
	};

	MenuWatch* MenuWatch::GetSingleton()
	{
		static auto singleton = new MenuWatch();
		return singleton;
	}

	void MenuWatch::Register()
	{
		const auto ui = RE::UI::GetSingleton();
		const auto sink = GetSingleton();
		if (!ui || sink->registered) {
			return;
		}
		sink->registered = true;
		ui->AddEventSink<RE::MenuOpenCloseEvent>(sink);
	}

	RE::BSEventNotifyControl MenuWatch::ProcessEvent(const RE::MenuOpenCloseEvent* a_event, RE::BSTEventSource<RE::MenuOpenCloseEvent>*)
	{
		if (a_event && !a_event->opening && a_event->menuName == RE::RaceSexMenu::MENU_NAME) {
			SKSE::log::debug("RaceSexMenu closed: releasing preset preview work");
			presets::ReleaseScene();
		}
		return RE::BSEventNotifyControl::kContinue;
	}

	void Install()
	{
		PostDisplay::Install();
	}
}
