#pragma once

#include <array>
#include <cstdint>
#include <functional>
#include <mutex>
#include <optional>

namespace openrm::compat
{
	class MessageBoxAnswers
	{
	public:
		using Handler = std::function<void(std::uint8_t)>;

		struct Ticket
		{
			std::uint8_t  offset;
			std::uint64_t generation;
		};

		std::optional<Ticket> Reserve(Handler a_answer)
		{
			if (!a_answer) {
				return {};
			}
			std::scoped_lock lock(mutex);
			for (std::size_t i = 0; i < slots.size(); ++i) {
				if (!slots[i].answer) {
					slots[i] = { ++generation, std::move(a_answer) };
					return Ticket{ static_cast<std::uint8_t>(i * 2), generation };
				}
			}
			return {};
		}

		void Dispatch(std::uint8_t a_button)
		{
			Handler answer;
			{
				std::scoped_lock lock(mutex);
				answer = std::move(slots[a_button / 2].answer);
			}
			if (answer) {
				answer(a_button % 2);
			}
		}

		void Reject(Ticket a_ticket)
		{
			Handler discarded;
			{
				std::scoped_lock lock(mutex);
				auto&            slot = slots[a_ticket.offset / 2];
				if (slot.generation == a_ticket.generation) {
					discarded = std::move(slot.answer);
				}
			}
			// destroy callbacks outside the lock
		}

		// boxes of the previous game are gone after a load
		void Clear()
		{
			std::array<Slot, 128> discarded;
			{
				std::scoped_lock lock(mutex);
				for (std::size_t i = 0; i < slots.size(); ++i) {
					discarded[i].answer = std::move(slots[i].answer);
					slots[i].generation = ++generation;
				}
			}
		}

	private:
		struct Slot
		{
			std::uint64_t generation{};
			Handler       answer;
		};

		// members
		std::mutex            mutex;
		std::array<Slot, 128> slots;
		std::uint64_t         generation{};
	};
}
