#pragma once

#include <RE/Skyrim.h>
#include <Windows.h>

namespace openrm::presets
{
	class CriticalSectionLock
	{
	public:
		enum class Mode
		{
			kWait,
			kTry
		};

		explicit CriticalSectionLock(REX::W32::CRITICAL_SECTION& a_section, Mode a_mode = Mode::kWait) :
			section(reinterpret_cast<CRITICAL_SECTION*>(&a_section))
		{
			if (a_mode == Mode::kTry) {
				locked = TryEnterCriticalSection(section) != FALSE;
			} else {
				EnterCriticalSection(section);
				locked = true;
			}
		}

		~CriticalSectionLock()
		{
			if (locked) {
				LeaveCriticalSection(section);
			}
		}

		CriticalSectionLock(const CriticalSectionLock&) = delete;
		CriticalSectionLock& operator=(const CriticalSectionLock&) = delete;

		explicit operator bool() const { return locked; }

	private:
		// members
		CRITICAL_SECTION* section;
		bool              locked{ false };
	};

	// never wait for the game's renderer
	class TryRendererLock : public CriticalSectionLock
	{
	public:
		TryRendererLock() :
			CriticalSectionLock(RE::BSGraphics::Renderer::GetSingleton()->GetLock(), Mode::kTry) {}
	};
}
