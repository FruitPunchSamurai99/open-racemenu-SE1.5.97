#include "StartupIndex.h"

#include <algorithm>
#include <cctype>
#include <glaze/json.hpp>
#include <stdexcept>

namespace openrm::detail
{
	struct JournalLine
	{
		std::optional<int>                                  version;
		std::optional<std::uint64_t>                        recipe;
		std::optional<std::uint64_t>                        key;
		std::optional<std::map<std::string, std::uint64_t>> assets;
	};

	// keys in alphabetical order, as the journal has always been written
	struct JournalRecord
	{
		std::map<std::string, std::uint64_t> assets;
		std::uint64_t                        key{ 0 };
		std::uint64_t                        recipe{ 0 };
		int                                  version{ 0 };
	};

	using Swap = std::tuple<std::string, std::string>;
	using RecipeModel = std::tuple<std::string, std::string, std::vector<Swap>, bool>;

	struct EscapedOpts : glz::opts
	{
		bool escape_control_characters{ true };
	};

	// written like the journal always was: control characters as \u001f, in lower case
	template <class T>
	std::string json_text(const T& a_value)
	{
		std::string text;
		if (const auto failed = glz::write<EscapedOpts{}>(a_value, text)) {
			throw std::runtime_error(glz::format_error(failed));
		}
		for (std::size_t i = 0; i < text.size(); ++i) {
			if (text[i] != '\\') {
				continue;
			}
			if (text[i + 1] == 'u') {
				for (std::size_t h = i + 2; h < i + 6; ++h) {
					text[h] = static_cast<char>(std::tolower(static_cast<unsigned char>(text[h])));
				}
			}
			++i;
		}
		return text;
	}

	// the text that is hashed into the cache key; must stay byte for byte the same
	struct RecipeText
	{
		std::uint32_t            kind{ 0 };
		std::vector<RecipeModel> models;
		std::string              scene;
	};
}

namespace openrm
{
	namespace
	{
		constexpr int            JOURNAL_VERSION = 1;
		constexpr std::size_t    MAX_LINE = 1024 * 1024;
		constexpr std::uintmax_t MAX_FILE = 256ull * 1024 * 1024;
		constexpr std::size_t    MAX_ASSETS = 1024;

		bool valid_asset(const std::string& a_asset)
		{
			return (a_asset.starts_with("meshes\\") || a_asset.starts_with("textures\\")) && !a_asset.contains("..") && !a_asset.contains(':');
		}
	}

	StartupAssets::StartupAssets(ReadAsset a_source, std::size_t a_budget) :
		source(std::move(a_source)), budget(a_budget)
	{
	}

	Bytes StartupAssets::Read(const std::string& a_path)
	{
		if (const auto found = bytes.find(a_path); found != bytes.end()) {
			order.splice(order.begin(), order, found->second.position);
			return found->second.data;
		}
		auto result = source(a_path);
		if (!digests.contains(a_path)) {
			digests[a_path] = AssetDigest(result);
		}
		if (result.size() <= budget) {
			while (used + result.size() > budget && !order.empty()) {
				const auto last = bytes.find(order.back());
				used -= last->second.data.size();
				bytes.erase(last);
				order.pop_back();
			}
			order.push_front(a_path);
			used += result.size();
			bytes.emplace(a_path, Entry{ result, order.begin() });
		}
		return result;
	}

	std::uint64_t StartupAssets::Digest(const std::string& a_path)
	{
		if (!digests.contains(a_path)) {
			Read(a_path);
		}
		return digests.at(a_path);
	}

	StartupIndex::StartupIndex(const std::filesystem::path& a_path) :
		path(a_path)
	{
		std::error_code size;
		if (const auto bytes = std::filesystem::file_size(a_path, size); !size && bytes > MAX_FILE) {
			unreadable = 1;
			error = "Index file too large";
			return;
		}
		std::ifstream in(a_path);
		std::string   line;
		while (std::getline(in, line)) {
			try {
				if (line.size() > MAX_LINE) {
					continue;
				}
				detail::JournalLine j;
				if (const auto failed = glz::read<glz::opts{ .null_terminated = false, .error_on_unknown_keys = false }>(j, line)) {
					throw std::runtime_error(glz::format_error(failed, line));
				}
				if (j.version.value_or(0) != JOURNAL_VERSION) {
					continue;
				}
				if (!j.recipe || !j.key || !j.assets) {
					throw std::runtime_error("incomplete entry");
				}
				StartupEntry entry{ *j.key, std::move(*j.assets) };
				if (!entry.key || entry.assets.empty() || entry.assets.size() > MAX_ASSETS) {
					continue;
				}
				if (std::ranges::all_of(entry.assets, [](const auto& a_item) { return valid_asset(a_item.first); })) {
					entries[*j.recipe] = std::move(entry);
				}
			} catch (const std::exception& e) {
				++unreadable;
				error = e.what();
			}
		}
		const bool interrupted = EndsMidLine(a_path);
		output.open(a_path, std::ios::app);
		if (output && interrupted) {
			output << '\n';
		}
	}

	std::uint64_t StartupIndex::Recipe(const Job& a_job)
	{
		detail::RecipeText recipe{ static_cast<std::uint32_t>(a_job.kind), {}, RENDERER_VERSION };
		for (const auto& m : a_job.models) {
			std::vector<detail::Swap> swaps;
			for (const auto& [name, path] : m.textureSwaps) {
				swaps.emplace_back(name, path);
			}
			recipe.models.emplace_back(m.path, m.diffuse, std::move(swaps), m.mannequin);
		}
		const auto text = detail::json_text(recipe);
		return AssetDigest(std::span(reinterpret_cast<const std::uint8_t*>(text.data()), text.size()));
	}

	const StartupEntry* StartupIndex::Find(std::uint64_t a_recipe) const
	{
		const auto found = entries.find(a_recipe);
		return found == entries.end() ? nullptr : &found->second;
	}

	void StartupIndex::Remember(std::uint64_t a_recipe, StartupEntry a_entry)
	{
		const auto previous = Find(a_recipe);
		if (!previous || previous->key != a_entry.key || previous->assets != a_entry.assets) {
			output << Record(a_recipe, a_entry) << '\n';
			output.flush();
		}
		entries[a_recipe] = std::move(a_entry);
	}

	std::unordered_set<std::uint64_t> StartupIndex::Compact(const std::unordered_set<std::uint64_t>& a_keep)
	{
		std::unordered_set<std::uint64_t> dropped;
		std::unordered_set<std::uint64_t> kept;
		for (const auto& [recipe, entry] : entries) {
			(a_keep.contains(recipe) ? kept : dropped).insert(entry.key);
		}
		if (dropped.empty()) {
			return {};
		}
		std::erase_if(entries, [&](const auto& a_item) { return !a_keep.contains(a_item.first); });
		output.close();
		output.open(path, std::ios::trunc);
		for (const auto& [recipe, entry] : entries) {
			output << Record(recipe, entry) << '\n';
		}
		output.close();
		output.open(path, std::ios::app);
		std::erase_if(dropped, [&](std::uint64_t a_key) { return kept.contains(a_key); });
		return dropped;
	}

	std::string StartupIndex::Record(std::uint64_t a_recipe, const StartupEntry& a_entry)
	{
		return detail::json_text(detail::JournalRecord{ a_entry.assets, a_entry.key, a_recipe, JOURNAL_VERSION });
	}

	bool StartupIndex::EndsMidLine(const std::filesystem::path& a_path)
	{
		std::ifstream in(a_path, std::ios::binary | std::ios::ate);
		if (!in || in.tellg() <= 0) {
			return false;
		}
		in.seekg(-1, std::ios::end);
		return in.get() != '\n';
	}
}
