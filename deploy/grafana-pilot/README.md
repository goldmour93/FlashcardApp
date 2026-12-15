# Grafana for the AWS pilot

Run Grafana locally with a loopback bind and authenticated access. Keep Prometheus running on port 9090 and the AWS scrape tunnel active. Set the process environment variable FLASHCARD_DASHBOARDS to the absolute path of this folder's dashboards directory. Point Grafana's provisioning setting at this folder's provisioning directory.

The dashboard shows per-Pod process CPU and working set, HTTP traffic and errors, histogram-estimated request latency and the number of healthy scrape targets. Latency measures server-side processing. The rule checks healthy scrape targets against the expected deployment size of two, with a 30-second pending period. A loss of a target can also mean exporter or tunnel trouble. Confirm the application's readiness separately.

Test only against the approved AWS pilot. Confirm two replicas and an inactive rule. Briefly scale the pilot API from two replicas to one and wait for the rule to fire, then restore two replicas and confirm the rule clears. Preserve the original replica count even when a test fails. External notification delivery is outside this local alert test.
