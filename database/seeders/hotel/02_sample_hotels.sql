-- Sample hotels across different Indian cities
-- Focus on Delhi since that's what our optimization query uses

-- Delhi hotels
INSERT INTO hotels (id, name, city, address, rating) VALUES
('DEL001', 'Grand Delhi Hotel', 'delhi', '123 Connaught Place', 4.5),
('DEL002', 'Business Suites Delhi', 'delhi', '456 Nehru Place', 4.2),
('DEL003', 'Luxury Palace Delhi', 'delhi', '789 Karol Bagh', 4.8),
('DEL004', 'Economy Stay Delhi', 'delhi', '321 Paharganj', 3.5),
('DEL005', 'Corporate Tower Delhi', 'delhi', '654 Gurgaon', 4.3),

-- Mumbai hotels
('BOM001', 'Mumbai Central Hotel', 'mumbai', '111 Marine Drive', 4.6),
('BOM002', 'Business Bay Mumbai', 'mumbai', '222 Bandra Kurla', 4.4),
('BOM003', 'Seaside Resort Mumbai', 'mumbai', '333 Juhu Beach', 4.7),

-- Bangalore hotels
('BLR001', 'Silicon Valley Bangalore', 'bangalore', '111 Electronic City', 4.4),
('BLR002', 'Tech Park Hotel', 'bangalore', '222 Whitefield', 4.2),

-- Hyderabad hotels
('HYD001', 'Pearl City Hotel', 'hyderabad', '111 HITEC City', 4.1),
('HYD002', 'Charminar Stays', 'hyderabad', '222 Old City', 3.7),

-- Chennai hotels
('MAA001', 'Garden City Hotel', 'chennai', '111 T Nagar', 4.0),
('MAA002', 'Marina Beach Resort', 'chennai', '222 Marina Beach', 4.4);