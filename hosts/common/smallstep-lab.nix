# Local Smallstep lab (Smallstep contract, Nov 2026 - ~Feb 2027): what the
# host has to provide so a lab install running in rootless Docker is reachable
# at https://*.local.lab.step.plumbing on this machine.
#
# At contract end: drop the import and rebuild.
{ lib, ... }:

let
  domain = "local.lab.step.plumbing";

  # Names under ${domain} served by the lab's ingress on 127.0.0.1.
  # control.infra is deliberately absent: it goes to a different entry point.
  # Each authority created in the lab also needs "<authority>.ca" added here.
  subdomains = [
    "app"
    "api"
    "auth"
    "gateway"
    "gateway.api"
    "scim.api"
    "inventory"
    "id"
    "ocsp"
    "att"
    "tunnel"
    "scif.infra"
    "approvalq.infra"
    "river.infra"
    "linkedca.api"
  ];

  names = [ domain ] ++ map (sub: "${sub}.${domain}") subdomains;
in
{
  # Let unprivileged processes bind ports 80 and up, so rootless Docker can
  # publish 80 and 443 (the documented rootless-Docker route for privileged
  # ports). Every local user process gains the same ability for 80-1023; 22
  # stays root-only. The firewall in hosts/common still blocks these ports
  # from other machines.
  boot.kernel.sysctl."net.ipv4.ip_unprivileged_port_start" = 80;

  # /etc/hosts can't hold a wildcard, hence the explicit list. One line per
  # name (rather than networking.hosts, which would append them all to the
  # "127.0.0.1 localhost" line) so localhost doesn't become their canonical
  # name. Remove this once the public wildcard record for *.${domain} exists.
  networking.extraHosts = lib.concatMapStrings (name: "127.0.0.1 ${name}\n") names;
}
