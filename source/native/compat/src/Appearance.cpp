#include "skee/Appearance.h"
#include "IPluginInterface.h"
#include "skee/Capabilities.h"

#include <RE/Skyrim.h>
#include <SKSE/SKSE.h>

namespace openrm::skee
{
	namespace
	{
		bool independent(RE::Actor* a_actor)
		{
			const auto player = RE::PlayerCharacter::GetSingleton();
			const auto base = a_actor ? a_actor->GetActorBase() : nullptr;
			return a_actor && base && !a_actor->IsPlayerRef() && !a_actor->GetParentCell() && a_actor->IsDynamicForm() && base->IsDynamicForm() &&
			       (!player || base != player->GetActorBase());
		}
	}

	struct Appearance::Impl
	{
		void Connect()
		{
			InterfaceExchangeMessage exchange;
			SKSE::GetMessagingInterface()->Dispatch(static_cast<std::uint32_t>(InterfaceExchangeMessage::kMessage_ExchangeInterface), &exchange, sizeof(exchange), "skee");
			map = exchange.interfaceMap;
			auto query = [&](const char* a_name, std::uint32_t& a_version) {
				const auto api = map ? map->QueryInterface(a_name) : nullptr;
				a_version = api ? api->GetVersion() : 0;
				return api;
			};
			const auto p = query("Preset", versions.preset);
			const auto o = query("Override", versions.overrides);
			const auto t = query("NiTransform", versions.transforms);
			const auto m = query("BodyMorph", versions.morphs);
			const auto l = query("Overlay", versions.overlays);
			SKSE::log::info("SKEE interfaces: Preset {}, Override {}, NiTransform {}, BodyMorph {}, Overlay {}",
				versions.preset, versions.overrides, versions.transforms, versions.morphs, versions.overlays);
			if (!Supported(versions)) {
				return;
			}
			preset = static_cast<IPresetInterface*>(p);
			overrides = static_cast<IOverrideInterface*>(o);
			transforms = static_cast<INiTransformInterface*>(t);
			morphs = static_cast<IBodyMorphInterface*>(m);
			overlays = static_cast<IOverlayInterface*>(l);
			resolved = true;
		}

		bool Resolve(std::string& a_error)
		{
			if (!resolved && !map) {
				Connect();
			}
			if (!map) {
				a_error = "SKEE interface exchange unavailable";
			} else if (!resolved) {
				a_error = "RaceMenu 0.5.0.0 required (unsupported SKEE interface versions)";
			}
			return resolved;
		}

		// members
		IInterfaceMap*         map{ nullptr };
		Versions               versions;
		IPresetInterface*      preset{ nullptr };
		IOverrideInterface*    overrides{ nullptr };
		INiTransformInterface* transforms{ nullptr };
		IBodyMorphInterface*   morphs{ nullptr };
		IOverlayInterface*     overlays{ nullptr };
		bool                   resolved{ false };
	};

	Appearance::Appearance() : impl(std::make_unique<Impl>()) {}
	Appearance::~Appearance() = default;

	void Appearance::Initialize()
	{
		if (!impl->resolved) {
			impl->Connect();
		}
	}

	bool Appearance::Ready(std::string& a_error) { return impl->Resolve(a_error); }

	bool Appearance::Load(RE::Actor* a_actor, const std::string& a_preset, const std::string& a_tint, std::string& a_error)
	{
		if (!independent(a_actor)) {
			a_error = "SKEE refused a non-isolated preview actor";
			return false;
		}
		if (!Ready(a_error)) {
			return false;
		}
		if (impl->preset->LoadPreset(a_preset.c_str(), a_tint.c_str(), a_actor, IPresetInterface::kPresetApplyAll)) {
			return true;
		}
		a_error = "SKEE could not load this preset";
		return false;
	}

	void Appearance::Clear(RE::Actor* a_actor)
	{
		if (!impl->resolved || !independent(a_actor)) {
			return;
		}
		impl->overrides->RemoveAllSkinOverridesByReference(a_actor);
		impl->overrides->RemoveAllArmorOverridesByReference(a_actor);
		impl->overrides->RemoveAllNodeOverridesByReference(a_actor);
		impl->transforms->RemoveAllReferenceTransforms(a_actor);
		impl->morphs->ClearMorphs(a_actor);
		impl->overlays->EraseOverlays(a_actor, false);
	}

	void Appearance::Apply(RE::Actor* a_actor)
	{
		if (!impl->resolved || !independent(a_actor)) {
			return;
		}
		impl->overlays->AddOverlays(a_actor, false);
		impl->overrides->SetNodeProperties(a_actor, true);
		impl->overrides->SetSkinProperties(a_actor, true);
		impl->transforms->UpdateNodeAllTransforms(a_actor);
	}
}
