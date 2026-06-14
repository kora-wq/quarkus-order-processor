package com.kora.orderprocessor;

import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.TestProfile;
import io.restassured.http.ContentType;
import org.junit.jupiter.api.Test;

import static io.restassured.RestAssured.given;
import static org.hamcrest.CoreMatchers.equalTo;
import static org.hamcrest.CoreMatchers.notNullValue;

@QuarkusTest
@TestProfile(MockAwsTestProfile.class)
class OrderResourceTest {

    @Test
    void submitOrderReturnsAcceptedWithPendingStatus() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "user-1",
                          "symbol": "AAPL",
                          "quantity": 10,
                          "price": 175.50,
                          "side": "BUY"
                        }
                        """)
                .when()
                .post("/api/orders")
                .then()
                .statusCode(202)
                .body("orderId", notNullValue())
                .body("status", equalTo("PENDING"));
    }

    @Test
    void submitOrderWithNegativeQuantityReturnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "user-1",
                          "symbol": "AAPL",
                          "quantity": -1,
                          "price": 175.50,
                          "side": "BUY"
                        }
                        """)
                .when()
                .post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", notNullValue());
    }

    @Test
    void submitOrderWithZeroPriceReturnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "user-1",
                          "symbol": "TSLA",
                          "quantity": 5,
                          "price": 0,
                          "side": "SELL"
                        }
                        """)
                .when()
                .post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", notNullValue());
    }

    @Test
    void submitOrderExceedingBalanceReturnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "user-1",
                          "symbol": "BRK",
                          "quantity": 1000,
                          "price": 600.00,
                          "side": "BUY"
                        }
                        """)
                .when()
                .post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", notNullValue());
    }

    @Test
    void submitOrderWithNullSideReturnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "user-1",
                          "symbol": "AAPL",
                          "quantity": 5,
                          "price": 175.50,
                          "side": null
                        }
                        """)
                .when()
                .post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", notNullValue());
    }

    @Test
    void submitOrderWithBlankUserIdReturnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "   ",
                          "symbol": "AAPL",
                          "quantity": 5,
                          "price": 175.50,
                          "side": "BUY"
                        }
                        """)
                .when()
                .post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", notNullValue());
    }
}
