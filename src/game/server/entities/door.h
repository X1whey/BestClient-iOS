/* (c) Shereef Marzouk. See "licence DDRace.txt" and the readme.txt in the root of the distribution for more information. */
#ifndef GAME_SERVER_ENTITIES_DOOR_H
#define GAME_SERVER_ENTITIES_DOOR_H

#include <game/server/entity.h>

class CServerGameWorld;

class CServerDoor : public CServerEntity
{
	vec2 m_To;
	void ResetCollision();
	int m_Length;
	vec2 m_Direction;

	CServerDoor(CServerGameWorld *pGameWorld, vec2 Pos, float Rotation, int Length,
		int Number);

public:
	static void Create(CServerGameWorld *pGameWorld, vec2 Pos, float Rotation, int Length, int Number); // bestclient

	void Reset() override;
	void Snap(int SnappingClient) override;
};

#endif // GAME_SERVER_ENTITIES_DOOR_H
