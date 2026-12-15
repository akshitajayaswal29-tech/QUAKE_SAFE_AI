
def analyze_earthquake(magnitude, depth_km):

    if magnitude < 3.0:
        risk = "Low"
        recommendation = "No major threat. Stay informed."

    elif magnitude < 5.0:
        risk = "Moderate"
        recommendation = "Stay alert. Follow safety updates."

    elif magnitude < 6.5:
        risk = "High"
        recommendation = "Drop, Cover, and Hold On if shaking occurs."

    else:
        risk = "Severe"
        recommendation = "Follow official emergency instructions. Protect yourself immediately."

    if depth_km < 10:
        depth_warning = "Shallow earthquake. Shaking may be stronger near the epicenter."
    elif depth_km < 70:
        depth_warning = "Intermediate depth earthquake."
    else:
        depth_warning = "Deep earthquake. Surface shaking may be reduced."

    return {
        "risk_level": risk,
        "recommendation": recommendation,
        "depth_analysis": depth_warning
    }
