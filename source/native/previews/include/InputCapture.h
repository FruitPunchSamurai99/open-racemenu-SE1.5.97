#pragma once

namespace openrm::input
{
	struct InputCapture
	{
		bool Button(bool a_pressed, bool a_down, bool a_overUi)
		{
			if (!a_pressed) {
				held = captured = false;
				return false;
			}
			if (a_down || !held) {
				held = true;
				captured = a_overUi;
			} else if (a_overUi) {
				captured = true;
			}
			return captured;
		}

		bool Move(bool a_overUi)
		{
			if (held && a_overUi) {
				captured = true;
			}
			return a_overUi || captured;
		}

		// members
		bool held{ false };
		bool captured{ false };
	};
}
