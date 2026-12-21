#pragma once

#include <cstddef>
#include <cstdint>
#include <type_traits>

namespace openrm
{
	// game destructor releases the resource without clearing it
	struct ResourceStreamStorage
	{
		std::uintptr_t niStream[4]{};
		void*          resource{ nullptr };
		void*          buffer{ nullptr };
		std::uint64_t  position{ 0 };
	};

	static_assert(sizeof(ResourceStreamStorage) == 0x38);
	static_assert(alignof(ResourceStreamStorage) == 8);
	static_assert(offsetof(ResourceStreamStorage, resource) == 0x20);
	static_assert(offsetof(ResourceStreamStorage, buffer) == 0x28);
	static_assert(offsetof(ResourceStreamStorage, position) == 0x30);
	static_assert(std::is_trivially_destructible_v<ResourceStreamStorage>);

	class ResourceStream final
	{
	public:
		using Open = void* (*)(void*, const char*, bool, void*);
		using Close = void (*)(void*);

		ResourceStream(Open a_open, Close a_close, const char* a_path) : close(a_close)
		{
			a_open(&storage, a_path, false, nullptr);
		}

		~ResourceStream() { close(&storage); }
		ResourceStream(const ResourceStream&) = delete;
		ResourceStream& operator=(const ResourceStream&) = delete;
		ResourceStream(ResourceStream&&) = delete;
		ResourceStream&     operator=(ResourceStream&&) = delete;
		[[nodiscard]] void* Borrowed() const noexcept { return storage.resource; }

	private:
		// members
		ResourceStreamStorage storage{};
		Close                 close;
	};
}
