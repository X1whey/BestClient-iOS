#ifndef GAME_CLIENT_UI_GESTURES_H
#define GAME_CLIENT_UI_GESTURES_H

#include <base/vmath.h>

#include <cmath>
#include <cstdint>
#include <vector>

/**
 * Recognizes iOS-like one-finger gestures for the user interface:
 * a swipe from the left screen edge to go back and a vertical drag to scroll.
 *
 * Positions are normalized to the screen (0..1 on both axes). The class does not
 * depend on the rest of the client, so it can be tested on its own.
 */
class CTouchGestures
{
public:
	static constexpr float EDGE_WIDTH = 0.05f; // fraction of the screen width in which a back swipe can start
	static constexpr float SLOP = 0.025f; // fraction of the screen height a finger has to move to be a drag
	static constexpr float BACK_DISTANCE = 0.15f; // fraction of the screen width which confirms the back swipe
	static constexpr float FLICK_DISTANCE = 0.05f; // minimum distance of a fast back swipe
	static constexpr float FLICK_VELOCITY = 0.8f; // screen widths per second of a fast back swipe

	class CFinger
	{
	public:
		int64_t m_Device = 0;
		int64_t m_Id = 0;
		vec2 m_Position = vec2(0.0f, 0.0f);
	};

	class CParams
	{
	public:
		bool m_BackAllowed = false;
		bool m_BackStartAllowed = true; // whether the finger did not start on something else, e.g. a button
		bool m_ScrollAllowed = false;
		float m_Aspect = 1.0f; // screen width divided by screen height
		float m_Time = 0.0f; // seconds
	};

	enum class EState
	{
		NONE,
		POSSIBLE,
		BACK,
		SCROLL,
		IGNORED,
	};

	void Reset()
	{
		*this = CTouchGestures();
	}

	// Must be called once per UI update.
	void Update(const std::vector<CFinger> &vFingers, const CParams &Params)
	{
		const bool WasArmed = m_Armed;
		m_BackTriggered = false;
		m_Armed = false;
		m_ArmedNow = false;
		m_Started = false;
		m_ScrollDelta = 0.0f;
		m_FlingVelocity = 0.0f;
		if(m_BlockUpdates > 0)
			--m_BlockUpdates;

		if(m_State == EState::NONE)
		{
			if(!vFingers.empty())
			{
				m_Started = true;
				if(vFingers.size() != 1)
				{
					m_State = EState::IGNORED;
					return;
				}
				m_State = EState::POSSIBLE;
				m_Finger = vFingers.front();
				m_StartPosition = m_LastPosition = m_Finger.m_Position;
				m_LastTime = Params.m_Time;
				m_Velocity = vec2(0.0f, 0.0f);
				m_BackCandidate = Params.m_BackAllowed && Params.m_BackStartAllowed && m_StartPosition.x <= EDGE_WIDTH;
			}
			return;
		}

		const CFinger *pFinger = nullptr;
		for(const CFinger &Finger : vFingers)
		{
			if(Finger.m_Device == m_Finger.m_Device && Finger.m_Id == m_Finger.m_Id)
				pFinger = &Finger;
		}

		if(m_State == EState::IGNORED)
		{
			if(vFingers.empty())
				m_State = EState::NONE;
			return;
		}

		if(pFinger == nullptr)
		{
			// The finger has been released.
			if(m_State == EState::BACK)
			{
				const float Distance = m_LastPosition.x - m_StartPosition.x;
				m_BackTriggered = Params.m_BackAllowed && (Distance >= BACK_DISTANCE || (Distance >= FLICK_DISTANCE && m_Velocity.x >= FLICK_VELOCITY));
				Block();
			}
			else if(m_State == EState::SCROLL)
			{
				m_FlingVelocity = m_Velocity.y;
				Block();
			}
			m_State = vFingers.empty() ? EState::NONE : EState::IGNORED;
			return;
		}

		const vec2 Position = pFinger->m_Position;
		const float TimeDelta = Params.m_Time - m_LastTime;
		const vec2 Delta = Position - m_LastPosition;
		if(TimeDelta > 0.0f)
		{
			m_Velocity = m_Velocity * 0.5f + (Delta / TimeDelta) * 0.5f;
			m_LastTime = Params.m_Time;
		}
		m_LastPosition = Position;

		if(m_State == EState::POSSIBLE)
		{
			// A second finger turns this into a different gesture.
			if(vFingers.size() != 1)
			{
				m_State = EState::IGNORED;
				return;
			}
			const vec2 Moved = vec2((Position.x - m_StartPosition.x) * Params.m_Aspect, Position.y - m_StartPosition.y);
			if(std::sqrt(Moved.x * Moved.x + Moved.y * Moved.y) < SLOP)
				return;
			if(m_BackCandidate && Params.m_BackAllowed && Moved.x > 1.5f * std::fabs(Moved.y))
			{
				m_State = EState::BACK;
			}
			else if(Params.m_ScrollAllowed && std::fabs(Moved.y) > 1.5f * std::fabs(Moved.x))
			{
				m_State = EState::SCROLL;
				// Include the distance which was needed to recognize the gesture.
				m_ScrollDelta = Position.y - m_StartPosition.y;
				Block();
				return;
			}
			else
			{
				m_State = EState::IGNORED;
				return;
			}
		}

		Block();
		if(m_State == EState::BACK)
		{
			m_Armed = Position.x - m_StartPosition.x >= BACK_DISTANCE;
			m_ArmedNow = m_Armed && !WasArmed;
		}
		else if(m_State == EState::SCROLL)
		{
			m_ScrollDelta = Delta.y;
		}
	}

	EState State() const { return m_State; }
	// Whether the finger belongs to a gesture, so it must not click or drag anything else.
	bool Blocking() const { return m_BlockUpdates > 0; }
	bool Started() const { return m_Started; }
	bool BackTriggered() const { return m_BackTriggered; }
	// Whether releasing the finger now goes back.
	bool Armed() const { return m_Armed; }
	// Whether the swipe became armed in this update.
	bool ArmedNow() const { return m_ArmedNow; }
	float BackProgress() const
	{
		if(m_State != EState::BACK)
			return 0.0f;
		const float Progress = (m_LastPosition.x - m_StartPosition.x) / BACK_DISTANCE;
		return Progress < 0.0f ? 0.0f : (Progress > 1.0f ? 1.0f : Progress);
	}
	vec2 StartPosition() const { return m_StartPosition; }
	// Vertical movement in this update while scrolling, as fraction of the screen height.
	float ScrollDelta() const { return m_ScrollDelta; }
	// Screen heights per second, only set in the update in which a scrolling finger was released.
	float FlingVelocity() const { return m_FlingVelocity; }

private:
	void Block()
	{
		// The UI delays touch clicks by one update, so keep blocking a bit after the release.
		m_BlockUpdates = 3;
	}

	EState m_State = EState::NONE;
	CFinger m_Finger;
	vec2 m_StartPosition = vec2(0.0f, 0.0f);
	vec2 m_LastPosition = vec2(0.0f, 0.0f);
	vec2 m_Velocity = vec2(0.0f, 0.0f);
	float m_LastTime = 0.0f;
	bool m_BackCandidate = false;
	bool m_BackTriggered = false;
	bool m_Armed = false;
	bool m_ArmedNow = false;
	bool m_Started = false;
	int m_BlockUpdates = 0;
	float m_ScrollDelta = 0.0f;
	float m_FlingVelocity = 0.0f;
};

#endif
