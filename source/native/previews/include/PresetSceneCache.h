#pragma once

#include "PreviewScene.h"
#include "TextUtil.h"

#include <algorithm>
#include <cstdint>
#include <format>
#include <limits>
#include <list>
#include <memory>
#include <ranges>
#include <span>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

namespace openrm::presets
{
	[[nodiscard]] inline std::string PresetIdentity(std::string_view a_path, std::string_view a_content)
	{
		auto path = openrm::text::to_lower(a_path);
		std::ranges::replace(path, '\\', '/');
		auto hash = FNV_OFFSET;
		for (const unsigned char c : a_content) {
			hash = openrm::detail::fnv(hash, c);
		}
		return std::format("{}|{}|{}", path, a_content.size(), hash);
	}

	[[nodiscard]] inline std::string SceneKey(std::string_view a_identity, std::uint32_t a_race, unsigned a_sex)
	{
		return std::format("{}|{}|{}", a_identity, a_race, a_sex);
	}

	struct SharedSceneResource
	{
		const void* identity;
		std::size_t bytes;
	};

	struct SceneMemory
	{
		std::size_t                      exclusive{ 0 };
		std::vector<SharedSceneResource> shared;
	};

	template <class T>
	class SceneCache
	{
	public:
		SceneCache(std::size_t a_entries, std::size_t a_bytes) : maxEntries(a_entries), maxBytes(a_bytes) {}

		std::shared_ptr<T> Find(const std::string& a_key)
		{
			for (auto it = entries.begin(); it != entries.end(); ++it) {
				if (it->key == a_key) {
					auto value = it->value;
					entries.splice(entries.begin(), entries, it);
					return value;
				}
			}
			return {};
		}

		void Put(std::string a_key, std::shared_ptr<T> a_value, std::size_t a_bytes)
		{
			Put(std::move(a_key), std::move(a_value), SceneMemory{ a_bytes, {} });
		}

		void Put(std::string a_key, std::shared_ptr<T> a_value, SceneMemory a_memory)
		{
			for (auto it = entries.begin(); it != entries.end(); ++it) {
				if (it->key == a_key) {
					entries.erase(it);
					break;
				}
			}
			if (!a_value || Measure(std::span(&a_memory, 1)) > maxBytes || !maxEntries) {
				Recount();
				return;
			}
			entries.push_front({ std::move(a_key), std::move(a_value), std::move(a_memory) });
			Recount();
			while (entries.size() > maxEntries || bytes > maxBytes) {
				entries.pop_back();
				Recount();
			}
		}

		void Clear()
		{
			entries.clear();
			bytes = 0;
		}

		[[nodiscard]] std::size_t Bytes() const { return bytes; }
		[[nodiscard]] std::size_t Size() const { return entries.size(); }

	private:
		struct Entry
		{
			std::string        key;
			std::shared_ptr<T> value;
			SceneMemory        memory;
		};

		[[nodiscard]] static std::size_t Measure(std::ranges::input_range auto&& a_memories)
		{
			std::unordered_map<const void*, std::size_t> shared;
			std::size_t                                  total = 0;
			const auto                                   add = [&](std::size_t a_n) { total += std::min(a_n, std::numeric_limits<std::size_t>::max() - total); };
			for (const SceneMemory& memory : a_memories) {
				add(memory.exclusive);
				for (const auto& r : memory.shared) {
					if (r.identity) {
						shared[r.identity] = std::max(shared[r.identity], r.bytes);
					} else {
						add(r.bytes);
					}
				}
			}
			for (const auto& [id, n] : shared) {
				add(n);
			}
			return total;
		}

		void Recount() { bytes = Measure(entries | std::views::transform(&Entry::memory)); }

		// members
		std::list<Entry> entries;
		std::size_t      bytes{ 0 };
		std::size_t      maxEntries;
		std::size_t      maxBytes;
	};
}
