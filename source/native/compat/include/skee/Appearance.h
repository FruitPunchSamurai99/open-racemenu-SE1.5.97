#pragma once

#include <memory>
#include <string>

namespace RE
{
	class Actor;
}

namespace openrm::skee
{
	class Appearance
	{
	public:
		Appearance();
		~Appearance();
		void Initialize();
		bool Ready(std::string& a_error);
		bool Load(RE::Actor* a_actor, const std::string& a_preset, const std::string& a_tint, std::string& a_error);
		void Clear(RE::Actor* a_actor);
		void Apply(RE::Actor* a_actor);

	private:
		struct Impl;

		// members
		std::unique_ptr<Impl> impl;
	};
}
