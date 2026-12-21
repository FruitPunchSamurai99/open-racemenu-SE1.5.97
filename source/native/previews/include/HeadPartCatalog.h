#pragma once

#include "PreviewScene.h"

#include <algorithm>
#include <ranges>
#include <unordered_map>
#include <unordered_set>

namespace openrm
{
	struct HeadPart
	{
		std::uint32_t              id{ 0 };
		PartKind                   kind{ PartKind::kHair };
		std::string                name;
		Model                      model;
		bool                       male{ false };
		bool                       female{ false };
		bool                       extra{ false };
		bool                       deleted{ false };
		bool                       playable{ false };
		std::vector<std::uint32_t> races;
		std::vector<std::uint32_t> extras;
	};

	[[nodiscard]] inline std::vector<Job> MakeCatalog(const std::vector<HeadPart>& a_parts)
	{
		std::unordered_map<std::uint32_t, const HeadPart*> byID;
		std::vector<const HeadPart*>                       heads;
		for (const auto& part : a_parts) {
			byID[part.id] = &part;
			if (part.kind == PartKind::kFace && !part.deleted && !part.extra && !part.model.path.empty()) {
				heads.push_back(&part);
			}
		}
		std::vector<Job>             jobs;
		std::vector<const HeadPart*> ordered;
		for (const auto& part : a_parts) {
			if (part.id && !part.deleted && (!part.extra || part.playable)) {
				ordered.push_back(&part);
			}
		}
		std::ranges::stable_sort(ordered, [](auto a_a, auto a_b) { return a_a->playable && !a_b->playable; });
		const auto contextHead = [&](const HeadPart& a_part, bool a_female) -> const HeadPart* {
			const HeadPart* head = nullptr;
			int             best = -1;
			for (const auto face : heads) {
				if (!(a_female ? face->female : face->male)) {
					continue;
				}
				const bool overlap = std::ranges::any_of(a_part.races, [&](auto a_race) { return std::ranges::contains(face->races, a_race); });
				const int  score = (overlap ? 10 : 0) + (face->name.contains("HeadNord") ? 1 : 0);
				if (score > best) {
					head = face;
					best = score;
				}
			}
			return head;
		};
		for (const auto item : ordered) {
			const auto&                       part = *item;
			std::vector<Model>                target;
			std::unordered_set<std::uint32_t> seen;
			std::vector<const HeadPart*>      pending{ &part };
			while (!pending.empty()) {
				const auto& current = *pending.back();
				pending.pop_back();
				if (current.deleted || !seen.insert(current.id).second) {
					continue;
				}
				if (!current.model.path.empty()) {
					auto model = current.model;
					model.mannequin = false;
					target.push_back(std::move(model));
				}
				for (const auto extra : current.extras | std::views::reverse) {
					if (const auto it = byID.find(extra); it != byID.end()) {
						pending.push_back(it->second);
					}
				}
			}
			const auto add = [&](Variant a_variant, const HeadPart* a_head) {
				Job job{ part.id, part.name, {}, part.kind, a_variant };
				if (a_head) {
					auto context = a_head->model;
					context.mannequin = true;
					job.models.push_back(std::move(context));
				}
				job.models.insert(job.models.end(), target.begin(), target.end());
				jobs.push_back(std::move(job));
			};
			if (part.kind == PartKind::kFace) {
				add(Variant::kOnly, nullptr);
				continue;
			}
			if (part.male == part.female) {
				const auto male = contextHead(part, false);
				const auto female = contextHead(part, true);
				if (female && female != male) {
					add(Variant::kMale, male);
					add(Variant::kFemale, female);
					continue;
				}
			}
			add(Variant::kOnly, contextHead(part, part.female && !part.male));
		}
		return jobs;
	}
}
