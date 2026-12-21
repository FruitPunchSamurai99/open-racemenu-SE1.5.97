#include "MenuDialogs.h"
#include "Scaleform.h"
#include "compat/NativeMessageBox.h"

namespace openrm::dialogs
{
	namespace
	{
		std::atomic<std::uint64_t> generation{ 0 };
		std::mutex                 mutex;

		struct Reply
		{
			std::uint64_t generation;
			double        token;
			bool          accepted;
		};

		std::optional<Reply> reply;

		class Answer final : public RE::IMessageBoxCallback
		{
		public:
			Answer(std::uint64_t a_request, double a_token) :
				request(a_request), token(a_token)
			{
			}

			void Run(std::uint8_t a_button) override
			{
				std::scoped_lock guard(mutex);
				if (request == generation) {
					reply = Reply{ request, token, a_button == 0 };
				}
			}

		private:
			// members
			std::uint64_t request;
			double        token;
		};

		class Confirm final : public RE::GFxFunctionHandler
		{
			void Call(Params& a_params) override
			{
				a_params.retVal->SetBoolean(false);
				if ((a_params.argCount != 3 && a_params.argCount != 4) || !a_params.args[0].IsString() || !a_params.args[1].IsString() || !a_params.args[2].IsNumber()) {
					return;
				}
				const bool notice = a_params.argCount == 4 && a_params.args[3].IsBool() && a_params.args[3].GetBool();
				const auto token = a_params.args[2].GetNumber();
				if (!std::isfinite(token) || token <= 0) {
					return;
				}
				std::string text = std::string(a_params.args[0].GetString()) + "\n\n" + a_params.args[1].GetString();
				if (text.size() > 8192 || !openrm::compat::MessageBoxAvailable()) {
					return;
				}
				const auto request = ++generation;
				SKSE::GetTaskInterface()->AddTask([request, token, notice, text = std::move(text)] {
					if (generation != request) {
						return;
					}
					const auto ui = RE::UI::GetSingleton();
					if (!ui || !ui->IsMenuOpen(RE::RaceSexMenu::MENU_NAME)) {
						Cancel();
						return;
					}
					const auto settings = RE::GameSettingCollection::GetSingleton();
					const auto label = [&](const char* a_key, const char* a_fallback) {
						const auto setting = settings ? settings->GetSetting(a_key) : nullptr;
						return setting ? setting->GetString() : a_fallback;
					};
					RE::BSTSmartPointer<RE::IMessageBoxCallback> callback{ new Answer(request, token) };
					const bool                                   shown = notice ? openrm::compat::ShowMessageBox(text.c_str(), callback.get(), label("sOk", "OK"), nullptr) : openrm::compat::ShowMessageBox(text.c_str(), callback.get(), label("sYes", "Yes"), label("sNo", "No"));
					if (!shown) {
						callback->Run(1);
					}
				});
				a_params.retVal->SetBoolean(true);
			}
		};

		class CancelHandler final : public RE::GFxFunctionHandler
		{
			void Call(Params&) override { Cancel(); }
		};

		class PlayerContext final : public RE::GFxFunctionHandler
		{
			void Call(Params& a_params) override
			{
				const auto player = RE::PlayerCharacter::GetSingleton();
				const auto npc = player ? player->GetActorBase() : nullptr;
				if (!npc || !npc->race) {
					return;
				}
				a_params.movie->CreateObject(a_params.retVal);
				a_params.retVal->SetMember("race", RE::GFxValue(static_cast<double>(npc->race->formID)));
				a_params.retVal->SetMember("sex", RE::GFxValue(static_cast<double>(npc->GetSex())));
			}
		};

		// playable races in data order, without RaceMenu's Papyrus
		class RaceForms final : public RE::GFxFunctionHandler
		{
			void Call(Params& a_params) override
			{
				const auto data = RE::TESDataHandler::GetSingleton();
				if (!data) {
					return;
				}
				const auto movie = a_params.movie;
				movie->CreateArray(a_params.retVal);
				for (const auto race : data->GetFormArray<RE::TESRace>()) {
					if (!race || !race->GetPlayable()) {
						continue;
					}
					RE::GFxValue form;
					RE::GFxValue name;
					RE::GFxValue bonuses;
					movie->CreateObject(&form);
					movie->CreateString(&name, race->GetFullName());
					movie->CreateArray(&bonuses);
					for (const auto& boost : race->data.skillBoosts) {
						RE::GFxValue entry;
						movie->CreateObject(&entry);
						entry.SetMember("skill", RE::GFxValue(static_cast<double>(std::to_underlying(boost.skill.get()))));
						entry.SetMember("bonus", RE::GFxValue(static_cast<double>(boost.bonus)));
						bonuses.PushBack(entry);
					}
					form.SetMember("formId", RE::GFxValue(static_cast<double>(race->formID)));
					form.SetMember("fullName", name);
					form.SetMember("skillBonuses", bonuses);
					form.SetMember("playable", RE::GFxValue(true));
					a_params.retVal->PushBack(form);
				}
			}
		};
	}

	void Cancel()
	{
		++generation;
		std::scoped_lock guard(mutex);
		reply.reset();
	}

	void RegisterFunctions(RE::GFxMovieView* a_movie, RE::GFxValue* a_root)
	{
		scaleform::AddFunction<Confirm>(a_movie, a_root, "ShowConfirmation");
		scaleform::AddFunction<CancelHandler>(a_movie, a_root, "CancelConfirmation");
		scaleform::AddFunction<PlayerContext>(a_movie, a_root, "GetPlayerContext");
		scaleform::AddFunction<RaceForms>(a_movie, a_root, "GetRaceForms");
	}

	void Publish(RE::GFxMovieView* a_movie)
	{
		std::optional<Reply> value;
		{
			std::scoped_lock guard(mutex);
			value = reply;
			reply.reset();
		}
		if (!value || value->generation != generation) {
			return;
		}
		RE::GFxValue result;
		a_movie->CreateObject(&result);
		result.SetMember("token", RE::GFxValue(value->token));
		result.SetMember("accepted", RE::GFxValue(value->accepted));
		a_movie->SetVariable("_root.ormConfirmationReply", result);
	}
}
