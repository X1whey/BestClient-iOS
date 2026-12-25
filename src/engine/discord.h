#ifndef ENGINE_DISCORD_H
#define ENGINE_DISCORD_H

#include "kernel.h"

#include <base/types.h>

#include <engine/serverbrowser.h>

class IDiscord : public IInterface
{
	MACRO_INTERFACE("discord")
public:
	virtual void Update(bool Enabled) = 0;

	virtual void ClearGameInfo() = 0;
};

IDiscord *CreateDiscord();

#endif // ENGINE_DISCORD_H
