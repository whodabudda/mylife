# Rserve for mylife stats. Shares the web container's network (see compose.yml),
# so Rails reaches it on localhost:6311 with no app-code changes.
FROM rocker/r-ver:4.4
RUN install2.r --error --skipinstalled Rserve ggplot2 lmtest && \
    printf 'remote disable\n' > /etc/Rserv.conf
EXPOSE 6311
CMD ["Rscript", "-e", "Rserve::run.Rserve(config.file='/etc/Rserv.conf')"]
