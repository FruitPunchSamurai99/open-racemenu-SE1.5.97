#pragma once

#include <type_traits>

namespace openrm::presets
{
	// TESNPC::Copy shares the default FaceData
	template <class FaceData, class Allocate>
	[[nodiscard]] bool EnsurePrivateFaceData(FaceData*& a_data, const FaceData* a_source, Allocate&& a_allocate)
	{
		static_assert(std::is_trivially_copyable_v<FaceData>);
		if (!a_data || a_data != a_source) {
			return true;
		}
		auto copy = a_allocate();
		if (!copy) {
			return false;
		}
		*copy = *a_data;
		a_data = copy;
		return true;
	}
}
