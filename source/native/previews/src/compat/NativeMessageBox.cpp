#include "compat/NativeMessageBox.h"
#include "compat/MessageBoxAnswers.h"

#include <REL/Offset2ID.h>

namespace openrm::compat
{
	namespace
	{
		constexpr std::int32_t MESSAGE_WARNING_TYPE = 4;
		constexpr std::int32_t MESSAGE_MENU_DEPTH = 10;

		MessageBoxAnswers answers;

		void answer(std::uint8_t a_button)
		{
			answers.Dispatch(a_button);
		}
	}

	void ClearMessageBoxes()
	{
		answers.Clear();
	}

	namespace
	{

		CreateMessageBox resolve_message_box()
		{
			// REL::RelocationID terminates the game if the ID is missing
			static const auto create = []() -> CreateMessageBox {
				const REL::Offset2ID entries;
				const auto           offset = MessageBoxOffset(entries);
				const auto&          module = REL::Module::get();
				const auto           code = module.segment(REL::Segment::textx);
				if (!offset || offset < code.offset() || offset - code.offset() >= code.size()) {
					SKSE::log::error("Native confirmation unavailable: CreateMessage entry missing or outside game code");
					return nullptr;
				}
				SKSE::log::info("Native confirmation: CreateMessage ID {} at RVA {:X}",
					MESSAGE_BOX_ID, offset);
				return reinterpret_cast<CreateMessageBox>(module.base() + offset);
			}();
			return create;
		}
	}

	namespace detail
	{
		bool create_message_box(CreateMessageBox a_create, const char* a_text,
			MessageBoxAnswer a_answer, std::uint8_t a_offset, const char* a_yes, const char* a_no)
		{
			if (!a_create || !a_text || !a_answer || !a_yes) {
				return false;
			}
			return a_no ? a_create(a_text, a_answer, a_offset, MESSAGE_WARNING_TYPE, MESSAGE_MENU_DEPTH, a_yes, a_no, static_cast<const char*>(nullptr)) : a_create(a_text, a_answer, a_offset, MESSAGE_WARNING_TYPE, MESSAGE_MENU_DEPTH, a_yes, static_cast<const char*>(nullptr));
		}
	}

	bool MessageBoxAvailable()
	{
		return resolve_message_box() != nullptr;
	}

	bool ShowMessageBox(const char* a_message, RE::IMessageBoxCallback* a_callback,
		const char* a_yes, const char* a_no)
	{
		const auto create = resolve_message_box();
		if (!create || !a_message || !a_callback || !a_yes) {
			return false;
		}
		const auto ticket = answers.Reserve([owned = RE::BSTSmartPointer<RE::IMessageBoxCallback>(a_callback)](std::uint8_t a_button) {
			owned->Run(a_button);
		});
		if (!ticket) {
			SKSE::log::error("Native confirmation: all answer slots occupied");
			return false;
		}
		const bool accepted = detail::create_message_box(create, a_message, answer, ticket->offset, a_yes, a_no);
		if (!accepted) {
			answers.Reject(*ticket);
			SKSE::log::warn("Native confirmation: the game rejected the dialog");
		}
		return accepted;
	}
}
