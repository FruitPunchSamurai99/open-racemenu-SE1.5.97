#include "PresetRuntimeState.h"

namespace openrm::presets
{
	namespace
	{
		constexpr auto PREFETCH_IDLE_DELAY = std::chrono::milliseconds(250);
	}

	void Runtime::SetPrefetchQueue(std::vector<std::string> a_paths)
	{
		prefetchQueue.assign(std::make_move_iterator(a_paths.begin()), std::make_move_iterator(a_paths.end()));
	}

	void Runtime::KickPrefetch()
	{
		const auto now = std::chrono::steady_clock::now();
		if (prefetchQueue.empty() || userInFlight != 0 || now - lastUserActivity < PREFETCH_IDLE_DELAY) {
			return;
		}
		if (prefetchRunning != 0 && prefetchSerial == serial) {
			return;
		}
		auto path = std::move(prefetchQueue.front());
		prefetchQueue.pop_front();
		auto lease = std::make_shared<PrefetchLease>(prefetchRunning, ++prefetchTickets);
		prefetchSerial = serial.load();
		DescribeAsync(std::move(path), 0, prefetchSerial, {}, std::move(lease));
	}
}
