#pragma once

#include <cstdint>

namespace openrm::presets
{
	[[nodiscard]] inline bool PreviewDynamicId(std::uint32_t a_id) { return a_id >= 0xFF000000; }

	template <class Form, class Registry>
	[[nodiscard]] bool OwnsPreviewRegistration(Form& a_form, std::uint32_t a_expected, Registry& a_registry)
	{
		return PreviewDynamicId(a_expected) && a_registry.Id(a_form) == a_expected &&
		       !a_registry.Temporary(a_form) && a_registry.Lookup(a_expected) == &a_form;
	}

	template <class Form, class Registry>
	[[nodiscard]] bool ActivatePreviewForm(Form& a_form, std::uint32_t& a_expected, Registry& a_registry)
	{
		if (a_expected) {
			return OwnsPreviewRegistration(a_form, a_expected, a_registry);
		}
		const auto previous = a_registry.Id(a_form);
		if (previous) {
			if (OwnsPreviewRegistration(a_form, previous, a_registry)) {
				a_expected = previous;
				return true;
			}
			if (!PreviewDynamicId(previous) || !a_registry.Temporary(a_form) || a_registry.Lookup(previous)) {
				return false;
			}
		}
		const auto next = a_registry.NextId();
		if (!PreviewDynamicId(next) || next == previous || a_registry.Lookup(next)) {
			return false;
		}
		if (previous) {
			a_registry.SetId(a_form, 0);
		}
		a_registry.ClearTemporary(a_form);
		a_expected = next;
		a_registry.SetId(a_form, next);
		return OwnsPreviewRegistration(a_form, a_expected, a_registry);
	}

	template <class Form, class Registry>
	[[nodiscard]] bool RetirePreviewForm(Form& a_form, std::uint32_t& a_expected, Registry& a_registry)
	{
		if (!a_expected) {
			return a_registry.Id(a_form) == 0;
		}
		if (!OwnsPreviewRegistration(a_form, a_expected, a_registry)) {
			return false;
		}
		a_registry.MakeTemporary(a_form);
		if (!a_registry.Temporary(a_form) || a_registry.Lookup(a_expected)) {
			return false;
		}
		a_registry.SetId(a_form, 0);
		if (a_registry.Id(a_form) != 0) {
			return false;
		}
		a_expected = 0;
		return true;
	}
}
