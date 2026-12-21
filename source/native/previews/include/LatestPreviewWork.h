#pragma once

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <mutex>
#include <optional>
#include <vector>

namespace openrm::presets
{
	class LatestPreviewWork
	{
	public:
		struct Job
		{
			std::uint64_t         serial;
			std::function<void()> run;
		};

		explicit LatestPreviewWork(const std::atomic<std::uint64_t>& a_serial, bool a_deferDestruction = false) : serial(a_serial), deferDestruction(a_deferDestruction) {}

		bool Post(std::uint64_t a_serial, std::function<void()> a_run)
		{
			std::optional<Job> previous;
			{
				std::scoped_lock lock(mutex);
				if (a_serial != serial) {
					return false;
				}
				previous.swap(pending);
				pending.emplace(Job{ a_serial, std::move(a_run) });
				if (previous && deferDestruction) {
					retired.push_back(std::move(previous->run));
					previous.reset();
				}
			}
			ready.notify_one();
			return true;
		}

		// prefetch: only into an empty slot, never in place of waiting work
		bool TryPost(std::uint64_t a_serial, std::function<void()> a_run)
		{
			{
				std::scoped_lock lock(mutex);
				if (a_serial != serial || pending) {
					return false;
				}
				pending.emplace(Job{ a_serial, std::move(a_run) });
			}
			ready.notify_one();
			return true;
		}

		bool Cancel(std::uint64_t a_serial)
		{
			return Post(a_serial, [] {});
		}

		std::optional<Job> Poll()
		{
			std::optional<Job> value;
			std::unique_lock   lock(mutex, std::try_to_lock);
			if (lock.owns_lock()) {
				value.swap(pending);
			}
			return value;
		}

		Job Wait()
		{
			std::vector<std::function<void()>> released;
			Job                                value{ serial.load(), [] {} };
			{
				std::unique_lock lock(mutex);
				ready.wait(lock, [&] { return pending.has_value() || !retired.empty(); });
				released.swap(retired);
				if (pending) {
					value = std::move(*pending);
					pending.reset();
				}
			}
			return value;
		}

		void Retire(std::function<void()> a_resource)
		{
			{
				std::scoped_lock lock(mutex);
				retired.push_back(std::move(a_resource));
			}
			ready.notify_one();
		}

		[[nodiscard]] bool Current(const Job& a_job) const { return a_job.serial == serial; }

	private:
		// members
		const std::atomic<std::uint64_t>&  serial;
		bool                               deferDestruction;
		std::mutex                         mutex;
		std::condition_variable            ready;
		std::optional<Job>                 pending;
		std::vector<std::function<void()>> retired;
	};
}
