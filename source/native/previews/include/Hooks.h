#pragma once

#include <RE/Skyrim.h>

namespace openrm::hooks
{
	class MenuWatch final : public RE::BSTEventSink<RE::MenuOpenCloseEvent>
	{
	public:
		// never destroyed
		[[nodiscard]] static MenuWatch* GetSingleton();
		static void                     Register();

		RE::BSEventNotifyControl ProcessEvent(const RE::MenuOpenCloseEvent* a_event, RE::BSTEventSource<RE::MenuOpenCloseEvent>* a_source) override;

	private:
		MenuWatch() = default;

		// members
		bool registered{ false };
	};

	void Install();
}
