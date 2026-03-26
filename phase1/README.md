Phase 1
================================================================================

TL;DR:
IPv6 can have significant advantages (most noticeably on the cost front), but it has to be done right to avoid security and operational risks. 
It's not a quick fix and due to the still limited adoption extra effort is needed (compared to IPv4) to set it up for production use.


What is IPv6
--------------------------------------------------------------------------------

IPv6 (Internet Protocol version 6) is the latest version of the Internet Protocol, which is the system that routes data packets across the internet. Every device that communicates over the internet needs an IP address, and IPv6 provides a huge increase in available addresses compared to IPv4.

Key points about IPv6:

- Address size: 128 bits, written as 8 groups of 4 hexadecimal digits (e.g., 2001:0db8:85a3:0000:0000:8a2e:0370:7334).
- Vast address space: ~3.4×10^38 addresses, enough to give unique IPs to essentially every device on the planet multiple times.
- Simplified routing: IPv6 removes some of the complexity of IPv4 NAT (Network Address Translation) by allowing globally unique addresses for devices.
- Built-in features: IPv6 includes native support for things like IPsec (security), multicast, and better auto-configuration.


| Feature                           | IPv4                                | IPv6                                                     |
| --------------------------------- | ----------------------------------- | -------------------------------------------------------- |
| Address size                      | 32-bit (e.g., `192.168.0.1`)        | 128-bit (e.g., `2001:0db8::1`)                           |
| Number of addresses               | ~4.3 billion                        | ~3.4×10^38 (near unlimited)                              |
| Header complexity                 | Simple, but often relies on NAT     | More complex, but simplified routing and no NAT required |
| NAT (Network Address Translation) | Commonly used to conserve addresses | Rarely needed                                            |
| Security                          | Optional (IPsec)                    | Built-in IPsec support                                   |
| Fragmentation                     | Performed by sender and routers     | Only performed by sender; routers do not fragment        |
| DNS                               | A-records (IPv4 addresses)          | AAAA-records (IPv6 addresses)                            |



Advantages of IPv6
--------------------------------------------------------------------------------

### Larger address space

- every device can have a globally routable IP
- no Network Address Translation (NAT) needed → simpler routing, fewer bottlenecks
- no NAT means:
  - potential cost savings
    - does not avoid egress cost, but NAT overhead (that can be significant)
    - NAT Gateway = $$$ per GB + hourly cost (AWS)
    - potential savings on public IPs
  - potential performance improvements
    - less latency overhead due to more direct routing paths in some cases




Disadvantages and Risks using IPv6
--------------------------------------------------------------------------------

### Adoption

- IPv6 is still not supported everywhere and by all services
- core VPN / routing is supported on most platforms (AWS, Google)
- internal service connectivity and support by service can be patchy
- most likely dual stack implementations rather than dedicated IPv6 implementations
  - risk for "silent" fallback to IPv4 (that requires more control / monitoring setup)
- public connectivity is generally supported between cloud providers, private connections are still still evolving and may need extra setup/services

Key take-away:
- for everything but experimental (or very dedicated) setups, the recommendation is to run a dual stack architecture
- that comes with added complexity and the risk to run into unforeseen issues


### Overhead

- logging/monitoring tools may not fully support IPv6
- some SDKs / libraries default to IPv4
- firewall rules may need changes to include IPv6 ranges
- MTU issues (especially with VPNs) https://thisbridgeistheroot.com/blog/navigating-mtu-concerns-in-ipv6-deployments
- debugging is harder (fewer mature tools)

### Security Risks

- unintended public exposure
- vast attack surface due to potential large number of addresses
- dual stack = double attack surface
- IPv6 commonly less established & monitored, so potentially a priority target for attackers
- Security controls often lag behind
	- firewalls configured only for IPv4
    	- e.g. IP allowlists only for IPv4, ...
	- IDS/IPS not inspecting IPv6 traffic
	- SIEM rules missing IPv6 logs
- NAT was never real security, but it acted like a barrier
	- hidden internal IPs
	- blocked unsolicited inbound traffic
- IPv6 introduces mechanisms that can be abused if unmanaged:
	- Neighbor Discovery Protocol (NDP)
	- Router Advertisements (RA)
	- SLAAC auto-configuration
	- in cloud environments
	- these are mostly controlled by the provider
	- risk is higher in hybrid / on-prem setups
- IPv6 can bypass controls designed for IPv4
	- Egress filtering not applied to IPv6
	- Data Loss Protection (DLP) tools ignoring IPv6 traffic
    - resulting in silent data exfiltration over IPv6 while IPv4 is tightly controlled

Bottom Line:
Even if technically possible, extra attention needs to be paid to make sure the security concerns are addressed properly.

