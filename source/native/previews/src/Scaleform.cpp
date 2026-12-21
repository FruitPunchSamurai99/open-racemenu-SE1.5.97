#include "Scaleform.h"
#include "GameData.h"
#include "MenuDialogs.h"
#include "PresetRuntime.h"
#include "PreviewTextures.h"
#include "Settings.h"
#include "TextUtil.h"

#include <cmath>
#include <limits>

namespace openrm::scaleform
{
	namespace
	{
		constexpr std::size_t MAX_PAINT_PATH = 512;
		constexpr std::size_t MAX_SETTING_VALUE = 32;

		class SetPreviewWindow final : public RE::GFxFunctionHandler
		{
		public:
			void Call(Params& a_params) override
			{
				std::vector<RE::FormID> ids;
				if (a_params.argCount && a_params.args[0].IsArray()) {
					for (std::uint32_t i = 0; i < a_params.args[0].GetArraySize() && i < PreviewTextures::WINDOW_LIMIT; ++i) {
						RE::GFxValue id;
						if (!a_params.args[0].GetElement(i, &id) || !id.IsNumber()) {
							continue;
						}
						if (const auto form = ToFormID(id.GetNumber())) {
							ids.push_back(*form);
						}
					}
				}
				PreviewTextures::GetSingleton()->SetThumbnailWindow(ids);
			}
		};

		class SetPaintWindow final : public RE::GFxFunctionHandler
		{
		public:
			void Call(Params& a_params) override
			{
				std::vector<std::string> paths;
				const double             type = a_params.argCount > 1 && a_params.args[1].IsNumber() ? a_params.args[1].GetNumber() : -1;
				if (a_params.argCount && a_params.args[0].IsArray()) {
					for (std::uint32_t i = 0; i < a_params.args[0].GetArraySize() && i < PreviewTextures::WINDOW_LIMIT; ++i) {
						RE::GFxValue path;
						if (!a_params.args[0].GetElement(i, &path) || !path.IsString()) {
							continue;
						}
						std::string value = path.GetString();
						if (value.empty() || value.size() > MAX_PAINT_PATH) {
							continue;
						}
						paths.push_back(std::move(value));
					}
				}
				PreviewTextures::GetSingleton()->SetPaintWindow(paths, type);
			}
		};

		class TintMasks final : public RE::GFxFunctionHandler
		{
		public:
			void Call(Params& a_params) override
			{
				a_params.movie->CreateArray(a_params.retVal);
				const auto player = RE::PlayerCharacter::GetSingleton();
				const auto race = player ? player->GetRace() : nullptr;
				if (!race || !a_params.argCount || !a_params.args[0].IsNumber()) {
					return;
				}
				const auto face = race->faceRelatedData[game::IsPlayerFemale() ? RE::SEXES::kFemale : RE::SEXES::kMale];
				if (!face || !face->tintMasks) {
					return;
				}
				const auto type = a_params.args[0].GetNumber();
				for (const auto mask : *face->tintMasks) {
					if (!mask || static_cast<double>(mask->texture.skinTone.underlying()) != type) {
						continue;
					}
					RE::GFxValue path;
					a_params.movie->CreateString(&path, mask->texture.file.textureName.c_str());
					a_params.retVal->PushBack(path);
				}
			}
		};

		class SaveSetting final : public RE::GFxFunctionHandler
		{
		public:
			void Call(Params& a_params) override
			{
				if (a_params.argCount < 3 || !a_params.args[0].IsString() || !a_params.args[1].IsString() || !a_params.args[2].IsString()) {
					return;
				}
				const std::string section = a_params.args[0].GetString();
				const std::string key = a_params.args[1].GetString();
				const std::string value = a_params.args[2].GetString();
				if (section != "Presets" || (key != "bShowDate" && key != "bShowSize" && key != "sSortBy") ||
					value.find_first_of("\r\n;#[]") != std::string::npos || value.size() > MAX_SETTING_VALUE) {
					return;
				}
				if (!Settings::Save(game::GetIniPath(), section, key, value)) {
					SKSE::log::warn("openrm.ini: could not save [{}] {}", section, key);
				}
			}
		};

		void export_settings(RE::GFxMovieView* a_movie, RE::GFxValue* a_root, const Settings& a_settings)
		{
			RE::GFxValue values;
			a_movie->CreateObject(&values);
			values.SetMember("bottomBarWrapWidth", RE::GFxValue(static_cast<double>(a_settings.bottomBarWrapWidth)));
			values.SetMember("bottomBarRowSpacing", RE::GFxValue(static_cast<double>(a_settings.bottomBarRowSpacing)));
			values.SetMember("bottomBarButtonScale", RE::GFxValue(static_cast<double>(a_settings.bottomBarButtonScale)));
			values.SetMember("presetShowDate", RE::GFxValue(a_settings.presetShowDate));
			values.SetMember("presetShowSize", RE::GFxValue(a_settings.presetShowSize));
			values.SetMember("uppercaseCategories", RE::GFxValue(a_settings.uppercaseCategories));
			values.SetMember("uppercaseTitles", RE::GFxValue(a_settings.uppercaseTitles));
			values.SetMember("uppercaseTabs", RE::GFxValue(a_settings.uppercaseTabs));
			values.SetMember("diamondSwatches", RE::GFxValue(a_settings.diamondSwatches));
			RE::GFxValue sortBy;
			RE::GFxValue dateFormat;
			a_movie->CreateString(&sortBy, a_settings.presetSortBy.c_str());
			a_movie->CreateString(&dateFormat, a_settings.presetDateFormat.c_str());
			values.SetMember("presetSortBy", sortBy);
			values.SetMember("presetDateFormat", dateFormat);
			a_root->SetMember("Settings", values);
		}

		void export_apprentice(RE::GFxMovieView* a_movie, RE::GFxValue* a_root)
		{
			const auto   options = ApprenticeOptions::Load(game::GetDirectory() / "Data/SKSE/Plugins/Apprentice.ini");
			RE::GFxValue values;
			a_movie->CreateObject(&values);
			values.SetMember("useClass", RE::GFxValue(options.useClass));
			values.SetMember("useTrait", RE::GFxValue(options.useTrait));
			a_root->SetMember("Apprentice", values);
		}
	}

	// SKSE calls this for every movie
	bool Register(RE::GFxMovieView* a_movie, RE::GFxValue* a_root)
	{
		const auto def = a_movie ? a_movie->GetMovieDef() : nullptr;
		const auto url = def ? def->GetFileURL() : nullptr;
		if (!url || !text::to_lower(url).contains("racesex_menu")) {
			return true;
		}
		presets::RegisterRuntime(a_movie, a_root);
		dialogs::RegisterFunctions(a_movie, a_root);
		AddFunction<SetPreviewWindow>(a_movie, a_root, "SetPreviewWindow");
		AddFunction<SetPaintWindow>(a_movie, a_root, "SetPaintWindow");
		AddFunction<TintMasks>(a_movie, a_root, "TintMasks");
		AddFunction<SaveSetting>(a_movie, a_root, "SaveSetting");
		const auto settings = Settings::Load(game::GetIniPath());
		export_settings(a_movie, a_root, settings);
		export_apprentice(a_movie, a_root);
		return true;
	}

	std::optional<RE::FormID> ToFormID(double a_number)
	{
		if (!std::isfinite(a_number) || a_number <= 0 || a_number > static_cast<double>(std::numeric_limits<RE::FormID>::max()) || std::floor(a_number) != a_number) {
			return std::nullopt;
		}
		return static_cast<RE::FormID>(a_number);
	}

	double GetNumber(RE::GFxMovieView* a_movie, const char* a_path)
	{
		RE::GFxValue value;
		return a_movie->GetVariable(&value, a_path) && value.IsNumber() ? value.GetNumber() : 0;
	}

	void SetNumber(RE::GFxMovieView* a_movie, const char* a_path, double a_number)
	{
		RE::GFxValue value;
		value.SetNumber(a_number);
		a_movie->SetVariable(a_path, value);
	}
}
