#include "PresetRuntimeState.h"
#include "TextUtil.h"
#include "skee/FormIdentity.h"

namespace openrm::presets
{
	namespace
	{
		constexpr std::array<std::string_view, 5> BASE_PLUGINS{ "skyrim.esm", "update.esm", "dawnguard.esm", "hearthfires.esm", "dragonborn.esm" };

		RE::BGSHeadPart* find_part(const PartIdentity& a_identity, const Document& a_doc)
		{
			const auto id = ResolveIdentity(a_identity, a_doc);
			if (!id.valid) {
				return nullptr;
			}
			if (!id.editorID.empty()) {
				return RE::TESForm::LookupByEditorID<RE::BGSHeadPart>(id.editorID);
			}
			const auto data = RE::TESDataHandler::GetSingleton();
			const auto file = data ? data->LookupModByName(id.plugin) : nullptr;
			if (!file || file->compileIndex == 0xff) {
				return nullptr;
			}
			return RE::TESForm::LookupByID<RE::BGSHeadPart>(openrm::skee::RuntimeFormId(id.localID, file->compileIndex, file->smallFileCompileIndex, file->IsLight()));
		}

		std::vector<Context> playable_contexts()
		{
			std::vector<Context> candidates;
			const auto           data = RE::TESDataHandler::GetSingleton();
			if (!data) {
				return candidates;
			}
			for (const auto race : data->GetFormArray<RE::TESRace>()) {
				if (!race || race->IsDeleted() || !race->data.flags.any(RE::RACE_DATA::Flag::kPlayable)) {
					continue;
				}
				for (std::uint8_t sex = 0; sex < 2; ++sex) {
					const auto face = race->faceRelatedData[sex];
					if (face && face->headParts) {
						candidates.push_back({ race->formID, sex });
					}
				}
			}
			return candidates;
		}
	}

	Description ResolveDescription(const std::string& a_path, Description a_out)
	{
		try {
			std::vector<PartConstraint>   constraints;
			std::vector<PartConstraint>   faces;
			std::string                   headNames;
			std::string                   missing;
			std::vector<RE::BGSHeadPart*> faceParts;
			for (auto& id : a_out.document.parts) {
				const auto     part = find_part(id, a_out.document);
				PartConstraint c;
				c.resolved = part && !part->IsDeleted();
				if (!c.resolved) {
					SKSE::log::warn("Preset {}: unresolved headpart '{}' (saved {:08X})", a_path, id.identifier, id.savedFormID);
					if (!missing.empty()) {
						missing += ", ";
					}
					missing += id.identifier.empty() ? std::to_string(id.savedFormID) : id.identifier;
				} else {
					c.male = part->flags.any(RE::BGSHeadPart::Flag::kMale);
					c.female = part->flags.any(RE::BGSHeadPart::Flag::kFemale);
					if (part->validRaces) {
						for (const auto race : part->validRaces->forms) {
							if (race) {
								c.races.push_back(race->formID);
							}
						}
					}
					if (part->type == RE::BGSHeadPart::HeadPartType::kFace) {
						faces.push_back(c);
						faceParts.push_back(part);
						headNames += " " + std::string(part->formEditorID.c_str());
					}
				}
				constraints.push_back(std::move(c));
			}
			const auto candidates = playable_contexts();
			a_out.inference = InferContext(constraints, candidates);
			if (a_out.inference.candidates.empty()) {
				a_out.inference.candidates = InferContext(faces, candidates).candidates;
			}
			if (a_out.inference.candidates.empty()) {
				a_out.inference.candidates = candidates;
			}
			for (auto c : a_out.inference.candidates) {
				const auto race = RE::TESForm::LookupByID<RE::TESRace>(c.race);
				a_out.contexts.push_back({ c, std::string(race->GetName()) + (c.sex ? " / Female" : " / Male") });
			}
			std::vector<std::string> plugins;
			for (const auto& name : a_out.document.mods | std::views::values) {
				auto lower = openrm::text::to_lower(name);
				if (!std::ranges::contains(BASE_PLUGINS, lower)) {
					plugins.push_back(std::move(lower));
				}
			}
			const auto score = [&](const ContextDescription& a_c) {
				const auto race = RE::TESForm::LookupByID<RE::TESRace>(a_c.value.race);
				const auto id = race->GetFormEditorID();
				RaceHints  hints;
				if (const auto face = race->faceRelatedData[a_c.value.sex]; face && face->headParts) {
					for (const auto part : *face->headParts) {
						hints.defaultFace |= part && std::ranges::contains(faceParts, part);
					}
				}
				if (const auto file = race->GetFile(0)) {
					hints.ownPlugin = std::ranges::contains(plugins, openrm::text::to_lower(file->GetFilename()));
				}
				return ContextHintScore(a_path, headNames, race->GetName(), id ? id : "", a_c.value.sex) + CustomRaceScore(a_path, id ? id : "", hints) + PartMatchScore(constraints, a_c.value);
			};
			std::vector<std::pair<int, ContextDescription>> ranked;
			ranked.reserve(a_out.contexts.size());
			for (auto& c : a_out.contexts) {
				const auto value = score(c);
				ranked.emplace_back(value, std::move(c));
			}
			std::ranges::sort(ranked, [](const auto& a_a, const auto& a_b) {
				return a_a.first != a_b.first ? a_a.first > a_b.first : a_a.second.label < a_b.second.label;
			});
			a_out.contexts.clear();
			for (auto& c : ranked | std::views::values) {
				a_out.contexts.push_back(std::move(c));
			}
			if (a_out.inference.missingParts) {
				a_out.warning = "Incomplete preview - missing: " + missing;
			}
		} catch (const std::exception& e) {
			a_out.error = e.what();
		}
		return a_out;
	}
}
