"""Universal logger configuration"""
import logging
import sys
from typing import Optional


def setup_logger(name: str = "buskar", level: Optional[int] = None) -> logging.Logger:
    """
    Setup a universal logger for the application.
    
    Args:
        name: Logger name
        level: Logging level (defaults to INFO)
        
    Returns:
        Configured logger instance
    """
    logger = logging.getLogger(name)
    
    if logger.handlers:
        return logger
    
    if level is None:
        level = logging.INFO
    
    logger.setLevel(level)
    
    # Console handler
    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setLevel(level)
    
    # Formatter
    formatter = logging.Formatter(
        '%(asctime)s - %(name)s - %(levelname)s - %(message)s',
        datefmt='%Y-%m-%d %H:%M:%S'
    )
    console_handler.setFormatter(formatter)
    
    logger.addHandler(console_handler)
    logger.propagate = False
    
    return logger


# Default application logger
log = setup_logger()

