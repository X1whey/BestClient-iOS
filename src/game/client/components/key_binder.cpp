/* (c) Magnus Auvinen. See licence.txt in the root of the distribution for more information. */
/* If you are missing that file, acquire a complete release at teeworlds.com.                */
#include "key_binder.h"

#include <algorithm>
#include <array>

#include <base/color.h>

#include <engine/font_icons.h>

#include <game/client/components/binds.h>
// bestclient
#include <game/client/components/bestclient/ui_theme/style.h>
// bestclient
#include <game/client/gameclient.h>
#include <game/client/ui.h>
#include <game/localization.h>

bool CKeyBinder::OnInput(const IInput::CEvent &Event)
{
	if(!m_TakeKey)
	{
		return false;
	}

	if(Event.m_Flags & IInput::FLAG_RELEASE)
	{
		int ModifierCombination = CBinds::GetModifierMask(Input());
		if(ModifierCombination == CBinds::GetModifierMaskOfKey(Event.m_Key))
		{
			ModifierCombination = KeyModifier::NONE;
		}
		m_Key = {Event.m_Key, ModifierCombination};
		m_TakeKey = false;
	}
	return true;
}

CKeyBinder::CKeyReaderResult CKeyBinder::DoKeyReader(CButtonContainer *pReaderButton, CButtonContainer *pClearButton, const CUIRect *pRect, const CBindSlot &CurrentBind, bool Activate)
{
	CKeyReaderResult Result = {CurrentBind, false};

	CUIRect KeyReaderButton, ClearButton;
	pRect->VSplitRight(pRect->h, &KeyReaderButton, &ClearButton);

	const int ClearButtonResult = Ui()->DoButton_FontIcon(
		pClearButton, FontIcon::TRASH,
		Result.m_Bind == CBindSlot(KEY_UNKNOWN, KeyModifier::NONE) ? 1 : 0,
		&ClearButton, BUTTONFLAG_LEFT, IGraphics::CORNER_R);

	const int ButtonResult = Ui()->DoButtonLogic(pReaderButton, 0, &KeyReaderButton, BUTTONFLAG_LEFT | BUTTONFLAG_RIGHT);
	if(ButtonResult == 1 || Activate)
	{
		m_pKeyReaderId = pReaderButton;
		m_TakeKey = true;
		m_Key = std::nullopt;
	}
	else if(ButtonResult == 2 || ClearButtonResult != 0)
	{
		Result.m_Bind = CBindSlot(KEY_UNKNOWN, KeyModifier::NONE);
	}

	if(m_pKeyReaderId == pReaderButton && m_Key.has_value())
	{
		if(m_Key.value().m_Key == KEY_ESCAPE)
		{
			Result.m_Aborted = true;
		}
		else
		{
			Result.m_Bind = m_Key.value();
		}
		m_pKeyReaderId = nullptr;
		m_Key = std::nullopt;
		Ui()->SetActiveItem(nullptr);
	}

	char aBuf[64];
	if(m_pKeyReaderId == pReaderButton && m_TakeKey)
	{
		str_copy(aBuf, Localize("Press a key…"));
	}
	else if(Result.m_Bind.m_Key == KEY_UNKNOWN)
	{
		aBuf[0] = '\0';
	}
	else
	{
		GameClient()->m_Binds.GetKeyBindName(Result.m_Bind.m_Key, Result.m_Bind.m_ModifierMask, aBuf, sizeof(aBuf));
	}

	// bestclient
	const bool TakingKey = m_pKeyReaderId == pReaderButton && m_TakeKey;
	if(TakingKey && !BestClientUiTheme::IsCustomUiBind())
		KeyReaderButton.Draw(ColorRGBA(0.0f, 1.0f, 0.0f, 0.4f), IGraphics::CORNER_L, 5.0f);
	else
		BestClientUiTheme::DrawUiBind(&KeyReaderButton, ColorRGBA(1.0f, 1.0f, 1.0f, TakingKey ? 0.4f : 0.5f * Ui()->ButtonColorMul(pReaderButton)), TakingKey, IGraphics::CORNER_L, 5.0f);
	// bestclient
	CUIRect Label;
	KeyReaderButton.HMargin(1.0f, &Label);
	Ui()->DoLabel(&Label, aBuf, Label.h * CUi::ms_FontmodHeight, TEXTALIGN_MC);

	return Result;
}

bool CKeyBinder::IsActive() const
{
	return m_TakeKey;
}

// bestclient: on-screen key list for touch devices without a hardware keyboard
void CKeyBinder::RenderKeyPicker()
{
#if defined(CONF_PLATFORM_IOS)
	static const int s_aKeys[] = {
		KEY_MOUSE_1, KEY_MOUSE_2, KEY_MOUSE_3, KEY_MOUSE_WHEEL_UP, KEY_MOUSE_WHEEL_DOWN,
		KEY_LCTRL, KEY_LSHIFT, KEY_LALT,
		KEY_SPACE, KEY_TAB, KEY_RETURN, KEY_BACKSPACE, KEY_DELETE, KEY_INSERT,
		KEY_HOME, KEY_END, KEY_PAGEUP, KEY_PAGEDOWN,
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
		KEY_A, KEY_B, KEY_C, KEY_D, KEY_E, KEY_F, KEY_G, KEY_H, KEY_I, KEY_J,
		KEY_K, KEY_L, KEY_M, KEY_N, KEY_O, KEY_P, KEY_Q, KEY_R, KEY_S, KEY_T,
		KEY_U, KEY_V, KEY_W, KEY_X, KEY_Y, KEY_Z,
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9,
		KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6,
		KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
		KEY_MINUS, KEY_EQUALS, KEY_BACKSLASH, KEY_SEMICOLON, KEY_APOSTROPHE,
		KEY_COMMA, KEY_PERIOD, KEY_SLASH,
	};
	constexpr int NumKeys = (int)std::size(s_aKeys);
	constexpr int Cols = 7;
	constexpr int Rows = (NumKeys + Cols - 1) / Cols + 1; // + one row for the cancel button

	CUIRect Screen = *Ui()->Screen();
	Screen.Draw(ColorRGBA(0.0f, 0.0f, 0.0f, 0.6f), IGraphics::CORNER_ALL, 0.0f);

	CUIRect Panel = Screen;
	Panel.Margin(8.0f, &Panel);

	const float ButtonH = std::min(Panel.h / Rows, 44.0f);
	const float ButtonW = Panel.w / Cols;

	static std::array<CButtonContainer, NumKeys> s_aButtons;

	for(int i = 0; i < NumKeys; ++i)
	{
		CUIRect Button;
		Button.x = Panel.x + (i % Cols) * ButtonW;
		Button.y = Panel.y + (i / Cols) * ButtonH;
		Button.w = ButtonW;
		Button.h = ButtonH;
		CUIRect Inner;
		Button.Margin(1.0f, &Inner);

		const int ButtonResult = Ui()->DoButtonLogic(&s_aButtons[i], 0, &Inner, BUTTONFLAG_LEFT);
		Inner.Draw(ColorRGBA(0.15f, 0.15f, 0.15f, Ui()->ButtonColorMul(&s_aButtons[i]) * 0.7f), IGraphics::CORNER_ALL, 4.0f);

		char aName[64];
		GameClient()->m_Binds.GetKeyBindName(s_aKeys[i], KeyModifier::NONE, aName, sizeof(aName));
		CUIRect Label;
		Inner.Margin(1.0f, &Label);
		Ui()->DoLabel(&Label, aName, Label.h * CUi::ms_FontmodHeight, TEXTALIGN_MC);

		if(ButtonResult == 1)
		{
			m_Key = CBindSlot(s_aKeys[i], KeyModifier::NONE);
			m_TakeKey = false;
			return;
		}
	}

	// cancel button in the last row
	static CButtonContainer s_CancelButton;
	CUIRect CancelButton;
	CancelButton.x = Panel.x;
	CancelButton.y = Panel.y + (Rows - 1) * ButtonH;
	CancelButton.w = Panel.w;
	CancelButton.h = ButtonH;
	CUIRect CancelInner;
	CancelButton.Margin(1.0f, &CancelInner);

	const int CancelResult = Ui()->DoButtonLogic(&s_CancelButton, 0, &CancelInner, BUTTONFLAG_LEFT);
	CancelInner.Draw(ColorRGBA(0.5f, 0.1f, 0.1f, Ui()->ButtonColorMul(&s_CancelButton) * 0.7f), IGraphics::CORNER_ALL, 4.0f);
	CUIRect CancelLabel;
	CancelInner.Margin(1.0f, &CancelLabel);
	Ui()->DoLabel(&CancelLabel, Localize("Cancel"), CancelLabel.h * CUi::ms_FontmodHeight, TEXTALIGN_MC);

	if(CancelResult == 1)
	{
		AbortPendingKey();
	}
#endif
}

bool CKeyBinder::AbortPendingKey()
{
	if(m_pKeyReaderId == nullptr)
		return false;
	m_Key = CBindSlot(KEY_ESCAPE, KeyModifier::NONE);
	m_TakeKey = false;
	return true;
}
