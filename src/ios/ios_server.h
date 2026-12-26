#ifndef IOS_IOS_SERVER_H
#define IOS_IOS_SERVER_H

#include <base/detect.h>

#if !defined(CONF_PLATFORM_IOS)
#error "This header should only be included when compiling for iOS"
#endif

#include <atomic>
#include <mutex>

#include <engine/server/server.h>

struct SIosEmbeddedServerControl
{
	std::atomic<bool> m_StopRequested{false};
	std::mutex m_ServerMutex;
	class CServer *m_pServer = nullptr;

	void RequestStop()
	{
		m_StopRequested.store(true);
		std::lock_guard<std::mutex> Lock(m_ServerMutex);
		if(m_pServer)
			m_pServer->RequestStop();
	}
	bool StopRequested() const { return m_StopRequested.load(); }
	void SetServer(class CServer *pServer)
	{
		std::lock_guard<std::mutex> Lock(m_ServerMutex);
		m_pServer = pServer;
	}
	void ClearServer()
	{
		std::lock_guard<std::mutex> Lock(m_ServerMutex);
		m_pServer = nullptr;
	}
};

extern "C" int IosRunEmbeddedServer(SIosEmbeddedServerControl *pControl, int argc, const char **argv);
extern "C" bool IosEmbeddedServerConfigMutationInProgress();
extern "C" bool IosEmbeddedServerIsRunningFlag();

#endif
